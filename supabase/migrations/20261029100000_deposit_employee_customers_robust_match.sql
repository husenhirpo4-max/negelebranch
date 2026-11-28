-- ============================================================
-- FIX: dep_employee_customers matched by Employee ID first and ONLY fell back
-- to the employee name when the ID returned zero rows. When the ID cell in the
-- customer file was blank/shared/different for some of an employee's rows (e.g.
-- Hussien Hirpo Boke, Arsi Negele manager), only the ID-matched rows were
-- returned and the remaining mapped customers were silently dropped.
-- Now a customer row belongs to the employee when EITHER the normalized
-- Employee ID OR the normalized name (also order-insensitive on name words)
-- matches. Rows are still limited to the caller's branch and the latest active
-- report. READ-ONLY; RLS and credential checks unchanged. No data is invented.
-- ============================================================

CREATE OR REPLACE FUNCTION public.dep_name_sorted_key(p_text TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $func$
    SELECT COALESCE(string_agg(w, '' ORDER BY w), '')
    FROM (
        SELECT regexp_replace(UPPER(t), '[^A-Z0-9]', '', 'g') AS w
        FROM regexp_split_to_table(COALESCE(p_text, ''), '\s+') AS t
    ) q
    WHERE w <> '';
$func$;

CREATE OR REPLACE FUNCTION public.dep_employee_customers(
    p_username TEXT,
    p_password TEXT,
    p_employee_staff_id TEXT DEFAULT NULL,
    p_employee_name TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    rep public.deposit_reports%ROWTYPE;
    rows_j JSONB;
    k_id TEXT;
    k_name TEXT;
    k_sorted TEXT;
    by_id INT := 0;
    by_name INT := 0;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    k_id := NULLIF(public.dep_norm_key(p_employee_staff_id), '');
    k_name := NULLIF(public.dep_norm_key(p_employee_name), '');
    k_sorted := NULLIF(public.dep_name_sorted_key(p_employee_name), '');

    SELECT * INTO rep FROM public.deposit_reports
    WHERE branch = c.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('report', NULL, 'rows', '[]'::JSONB, 'matched_by', NULL);
    END IF;

    IF k_id IS NULL AND k_name IS NULL THEN
        RETURN jsonb_build_object(
            'report', jsonb_build_object(
                'id', rep.id, 'branch', rep.branch,
                'original_filename', rep.original_filename,
                'uploaded_at', rep.uploaded_at, 'uploaded_by', rep.uploaded_by,
                'confirmed_at', rep.confirmed_at,
                'reference_status', rep.reference_status,
                'performance_date', rep.performance_date),
            'rows', '[]'::JSONB, 'matched_by', NULL);
    END IF;

    SELECT COALESCE(jsonb_agg(to_jsonb(x) - 'm_id' - 'm_name' ORDER BY x.customer_name NULLS LAST, x.account_number), '[]'::JSONB),
           COALESCE(SUM(CASE WHEN x.m_id THEN 1 ELSE 0 END), 0),
           COALESCE(SUM(CASE WHEN x.m_name THEN 1 ELSE 0 END), 0)
    INTO rows_j, by_id, by_name
    FROM (
        SELECT DISTINCT ON (UPPER(COALESCE(d.account_number, d.id::TEXT)), UPPER(COALESCE(d.customer_name, '')))
               d.id, d.source_row, d.employee_staff_id, d.employee_name, d.position_raw,
               d.branch_raw, d.account_number, d.customer_name, d.customer_contact,
               d.yesterday_deposit, d.deposit_today, d.diff_vs_yesterday, d.june30_balance,
               d.diff_vs_june30, d.month_end_balance, d.target_plan, d.row_date,
               d.warnings, d.created_at,
               (k_id IS NOT NULL AND public.dep_norm_key(d.employee_staff_id) = k_id) AS m_id,
               ((k_name IS NOT NULL AND public.dep_norm_key(d.employee_name) = k_name)
                OR (k_sorted IS NOT NULL AND public.dep_name_sorted_key(d.employee_name) = k_sorted)) AS m_name
        FROM public.deposit_customer_rows d
        WHERE d.report_id = rep.id
          AND d.branch = c.branch
          AND (
                (k_id IS NOT NULL AND public.dep_norm_key(d.employee_staff_id) = k_id)
             OR (k_name IS NOT NULL AND public.dep_norm_key(d.employee_name) = k_name)
             OR (k_sorted IS NOT NULL AND public.dep_name_sorted_key(d.employee_name) = k_sorted)
          )
        ORDER BY UPPER(COALESCE(d.account_number, d.id::TEXT)), UPPER(COALESCE(d.customer_name, '')), d.source_row NULLS LAST
        LIMIT 20000
    ) x;

    RETURN jsonb_build_object(
        'report', jsonb_build_object(
            'id', rep.id, 'branch', rep.branch,
            'original_filename', rep.original_filename,
            'uploaded_at', rep.uploaded_at, 'uploaded_by', rep.uploaded_by,
            'confirmed_at', rep.confirmed_at,
            'reference_status', rep.reference_status,
            'performance_date', rep.performance_date),
        'rows', COALESCE(rows_j, '[]'::JSONB),
        'matched_by', CASE
            WHEN jsonb_array_length(COALESCE(rows_j, '[]'::JSONB)) = 0 THEN NULL
            WHEN by_id > 0 AND by_name > 0 THEN 'employee_id_and_name'
            WHEN by_id > 0 THEN 'employee_id'
            ELSE 'employee_name' END);
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_employee_customers(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_employee_customers(TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;
