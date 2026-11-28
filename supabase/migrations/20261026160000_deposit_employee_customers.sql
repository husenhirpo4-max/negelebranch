-- ============================================================
-- DEPOSIT PERFORMANCE: EMPLOYEE -> CUSTOMER LIST (June 30 classification)
-- Root causes fixed:
--  1. dep_active_customer_rows matched employees by an exact string compare on
--     employee_staff_id only. Spacing / case / punctuation differences, or a
--     blank ID cell in the customer file, returned zero rows.
--  2. The UI skipped the query entirely when the employee row had no ID.
-- This function matches by NORMALIZED Employee ID first and falls back to
-- NORMALIZED employee name, always inside the caller's own branch and the
-- latest active report. Access model is unchanged: RLS stays enabled with no
-- direct policies; credentials and branch are verified inside the function.
-- Status is computed numerically from the ACTUAL balances (current vs June 30);
-- nothing is fabricated and unreadable values stay NULL.
-- ============================================================

CREATE OR REPLACE FUNCTION public.dep_norm_key(p_text TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $func$
    SELECT regexp_replace(UPPER(COALESCE(p_text, '')), '[^A-Z0-9]', '', 'g');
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
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    k_id := NULLIF(public.dep_norm_key(p_employee_staff_id), '');
    k_name := NULLIF(public.dep_norm_key(p_employee_name), '');

    SELECT * INTO rep FROM public.deposit_reports
    WHERE branch = c.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('report', NULL, 'rows', '[]'::JSONB, 'matched_by', NULL);
    END IF;

    -- 1) Normalized Employee ID
    IF k_id IS NOT NULL THEN
        SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.customer_name NULLS LAST, x.account_number), '[]'::JSONB)
        INTO rows_j
        FROM (
            SELECT DISTINCT ON (UPPER(COALESCE(d.account_number, d.id::TEXT)), UPPER(COALESCE(d.customer_name, '')))
                   d.id, d.source_row, d.employee_staff_id, d.employee_name, d.position_raw,
                   d.branch_raw, d.account_number, d.customer_name, d.customer_contact,
                   d.yesterday_deposit, d.deposit_today, d.diff_vs_yesterday, d.june30_balance,
                   d.diff_vs_june30, d.month_end_balance, d.target_plan, d.row_date,
                   d.warnings, d.created_at
            FROM public.deposit_customer_rows d
            WHERE d.report_id = rep.id
              AND d.branch = c.branch
              AND public.dep_norm_key(d.employee_staff_id) = k_id
            ORDER BY UPPER(COALESCE(d.account_number, d.id::TEXT)), UPPER(COALESCE(d.customer_name, '')), d.source_row NULLS LAST
            LIMIT 20000
        ) x;
        IF jsonb_array_length(rows_j) > 0 THEN
            RETURN jsonb_build_object(
                'report', jsonb_build_object(
                    'id', rep.id, 'branch', rep.branch,
                    'original_filename', rep.original_filename,
                    'uploaded_at', rep.uploaded_at, 'uploaded_by', rep.uploaded_by,
                    'confirmed_at', rep.confirmed_at,
                    'reference_status', rep.reference_status,
                    'performance_date', rep.performance_date),
                'rows', rows_j,
                'matched_by', 'employee_id');
        END IF;
    END IF;

    -- 2) Fallback: normalized employee name inside the same report + branch
    IF k_name IS NOT NULL THEN
        SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.customer_name NULLS LAST, x.account_number), '[]'::JSONB)
        INTO rows_j
        FROM (
            SELECT DISTINCT ON (UPPER(COALESCE(d.account_number, d.id::TEXT)), UPPER(COALESCE(d.customer_name, '')))
                   d.id, d.source_row, d.employee_staff_id, d.employee_name, d.position_raw,
                   d.branch_raw, d.account_number, d.customer_name, d.customer_contact,
                   d.yesterday_deposit, d.deposit_today, d.diff_vs_yesterday, d.june30_balance,
                   d.diff_vs_june30, d.month_end_balance, d.target_plan, d.row_date,
                   d.warnings, d.created_at
            FROM public.deposit_customer_rows d
            WHERE d.report_id = rep.id
              AND d.branch = c.branch
              AND public.dep_norm_key(d.employee_name) = k_name
            ORDER BY UPPER(COALESCE(d.account_number, d.id::TEXT)), UPPER(COALESCE(d.customer_name, '')), d.source_row NULLS LAST
            LIMIT 20000
        ) x;
    ELSE
        rows_j := '[]'::JSONB;
    END IF;

    RETURN jsonb_build_object(
        'report', jsonb_build_object(
            'id', rep.id, 'branch', rep.branch,
            'original_filename', rep.original_filename,
            'uploaded_at', rep.uploaded_at, 'uploaded_by', rep.uploaded_by,
            'confirmed_at', rep.confirmed_at,
            'reference_status', rep.reference_status,
            'performance_date', rep.performance_date),
        'rows', COALESCE(rows_j, '[]'::JSONB),
        'matched_by', CASE WHEN jsonb_array_length(COALESCE(rows_j, '[]'::JSONB)) > 0 THEN 'employee_name' ELSE NULL END);
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_employee_customers(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_employee_customers(TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;

-- Helpful indexes for the normalized lookups.
CREATE INDEX IF NOT EXISTS idx_dep_cust_emp_norm
    ON public.deposit_customer_rows (report_id, (regexp_replace(UPPER(COALESCE(employee_staff_id, '')), '[^A-Z0-9]', '', 'g')));
CREATE INDEX IF NOT EXISTS idx_dep_cust_name_norm
    ON public.deposit_customer_rows (report_id, (regexp_replace(UPPER(COALESCE(employee_name, '')), '[^A-Z0-9]', '', 'g')));
