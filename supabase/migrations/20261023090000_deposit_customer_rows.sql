-- ============================================================
-- DEPOSIT PERFORMANCE: CUSTOMER-LEVEL RECORDS (15-column report)
-- Root causes fixed:
--  1. The 15-column report is customer-level (many rows per employee with
--     Customer_Name, Customer_Contact, Account Number) but only one row per
--     employee could be stored, so customer data was dropped/collapsed.
--  2. Storage object policy regex rejected .csv paths.
-- Access model is unchanged: RLS enabled, NO direct policies; every read/write
-- goes through credential-checked SECURITY DEFINER functions that enforce the
-- caller's branch.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.deposit_customer_rows (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id UUID NOT NULL REFERENCES public.deposit_reports(id) ON DELETE CASCADE,
    branch TEXT NOT NULL,
    source_row INTEGER,
    employee_staff_id TEXT,
    employee_name TEXT,
    position_raw TEXT,
    branch_raw TEXT,
    account_number TEXT,
    customer_name TEXT,
    customer_contact TEXT,
    yesterday_deposit NUMERIC(20, 2),
    deposit_today NUMERIC(20, 2),
    diff_vs_yesterday NUMERIC(20, 2),
    june30_balance NUMERIC(20, 2),
    diff_vs_june30 NUMERIC(20, 2),
    month_end_balance NUMERIC(20, 2),
    target_plan NUMERIC(20, 2),
    row_date DATE,
    warnings TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_dep_cust_report ON public.deposit_customer_rows (report_id);
CREATE INDEX IF NOT EXISTS idx_dep_cust_emp
    ON public.deposit_customer_rows (report_id, employee_staff_id);

ALTER TABLE public.deposit_customer_rows ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.deposit_customer_rows FROM anon, authenticated;

-- Storage policies: allow csv paths as well.
DROP POLICY IF EXISTS "deposit_reports_storage_insert" ON storage.objects;
CREATE POLICY "deposit_reports_storage_insert"
ON storage.objects FOR INSERT
WITH CHECK (
    bucket_id = 'deposit-reports'
    AND name ~ '^[a-f0-9\-]{36}/[a-f0-9\-]{36}\.(xlsx|xls|csv|pdf|png|jpg|jpeg)$'
);

DROP POLICY IF EXISTS "deposit_reports_storage_select" ON storage.objects;
CREATE POLICY "deposit_reports_storage_select"
ON storage.objects FOR SELECT
USING (
    bucket_id = 'deposit-reports'
    AND name ~ '^[a-f0-9\-]{36}/[a-f0-9\-]{36}\.(xlsx|xls|csv|pdf|png|jpg|jpeg)$'
);

-- Save the customer-level rows of the ACTIVE report (replaces previous rows of
-- the same report only). Values are stored exactly as parsed; unreadable
-- numbers become NULL and are flagged, never coerced to zero. Duplicate source
-- rows (same employee id + account number + customer) are skipped.
CREATE OR REPLACE FUNCTION public.dep_save_customer_rows(
    p_username TEXT,
    p_password TEXT,
    p_report_id UUID,
    p_rows JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    r public.deposit_reports%ROWTYPE;
    item JSONB;
    inserted INT := 0;
    dupes INT := 0;
    skipped INT := 0;
    seen TEXT[] := ARRAY[]::TEXT[];
    k TEXT;
    sid TEXT;
    acc TEXT;
    cname TEXT;
    raw_txt TEXT;
    item_date DATE;
    v_dep NUMERIC(20, 2);
    v_yday NUMERIC(20, 2);
    v_dy NUMERIC(20, 2);
    v_j30 NUMERIC(20, 2);
    v_dj30 NUMERIC(20, 2);
    v_me NUMERIC(20, 2);
    v_tgt NUMERIC(20, 2);
    warn_v TEXT;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT * INTO r FROM public.deposit_reports WHERE id = p_report_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, r.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    IF r.reference_status <> 'active' THEN
        RAISE EXCEPTION 'ALREADY_PROCESSED';
    END IF;
    IF p_rows IS NULL OR jsonb_typeof(p_rows) <> 'array' OR jsonb_array_length(p_rows) = 0 THEN
        RAISE EXCEPTION 'NO_ROWS';
    END IF;

    DELETE FROM public.deposit_customer_rows WHERE report_id = p_report_id;

    FOR item IN SELECT * FROM jsonb_array_elements(p_rows) LOOP
        sid := NULLIF(btrim(COALESCE(item->>'employee_staff_id', '')), '');
        acc := NULLIF(btrim(COALESCE(item->>'account_number', '')), '');
        cname := NULLIF(btrim(COALESCE(item->>'customer_name', '')), '');
        IF sid IS NULL AND acc IS NULL AND cname IS NULL THEN
            skipped := skipped + 1;
            CONTINUE;
        END IF;

        k := UPPER(COALESCE(sid, '')) || '|' || COALESCE(acc, '') || '|' || UPPER(COALESCE(cname, ''));
        IF acc IS NOT NULL AND k = ANY(seen) THEN
            dupes := dupes + 1;
            CONTINUE;
        END IF;
        seen := array_append(seen, k);

        warn_v := NULL;
        v_yday := public.dep_try_numeric(item->>'yesterday_deposit');
        v_dep := public.dep_try_numeric(item->>'deposit_today');
        v_dy := public.dep_try_numeric(item->>'diff_vs_yesterday');
        v_j30 := public.dep_try_numeric(item->>'june30_balance');
        v_dj30 := public.dep_try_numeric(item->>'diff_vs_june30');
        v_me := public.dep_try_numeric(item->>'month_end_balance');
        v_tgt := public.dep_try_numeric(item->>'target_plan');

        IF NULLIF(btrim(COALESCE(item->>'deposit_today', '')), '') IS NOT NULL AND v_dep IS NULL THEN
            warn_v := 'Unreadable Outstanding Deposit_Today';
        END IF;
        IF NULLIF(btrim(COALESCE(item->>'diff_vs_june30', '')), '') IS NOT NULL AND v_dj30 IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable Deposit Difference Today_vs_June30';
        END IF;

        item_date := NULL;
        raw_txt := btrim(COALESCE(item->>'row_date', ''));
        IF raw_txt ~ '^\d{4}-\d{2}-\d{2}$' THEN
            BEGIN
                item_date := raw_txt::DATE;
            EXCEPTION WHEN OTHERS THEN
                item_date := NULL;
            END;
        END IF;

        INSERT INTO public.deposit_customer_rows (
            report_id, branch, source_row, employee_staff_id, employee_name,
            position_raw, branch_raw, account_number, customer_name, customer_contact,
            yesterday_deposit, deposit_today, diff_vs_yesterday, june30_balance,
            diff_vs_june30, month_end_balance, target_plan, row_date, warnings
        ) VALUES (
            p_report_id, r.branch,
            CASE WHEN COALESCE(item->>'source_row', '') ~ '^\d+$' THEN (item->>'source_row')::INT ELSE NULL END,
            sid, NULLIF(btrim(COALESCE(item->>'employee_name', '')), ''),
            NULLIF(btrim(COALESCE(item->>'position', '')), ''),
            NULLIF(btrim(COALESCE(item->>'branch', '')), ''),
            acc, cname, NULLIF(btrim(COALESCE(item->>'customer_contact', '')), ''),
            v_yday, v_dep, v_dy, v_j30, v_dj30, v_me, v_tgt, item_date, warn_v
        );
        inserted := inserted + 1;
    END LOOP;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (p_report_id, 'customer_rows_saved', c.username,
            inserted::TEXT || ' customer rows, ' || dupes::TEXT || ' duplicates skipped');

    RETURN jsonb_build_object('rows', inserted, 'duplicates', dupes, 'skipped', skipped);
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_save_customer_rows(TEXT, TEXT, UUID, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_save_customer_rows(TEXT, TEXT, UUID, JSONB) TO anon, authenticated;

-- Customer rows of the LATEST ACTIVE report of the caller's own branch.
-- Optionally restricted to ONE employee by Employee ID (never by name alone).
-- Includes report metadata so the UI can show report id / status / dates.
CREATE OR REPLACE FUNCTION public.dep_active_customer_rows(
    p_username TEXT,
    p_password TEXT,
    p_employee_staff_id TEXT DEFAULT NULL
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
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    SELECT * INTO rep FROM public.deposit_reports
    WHERE branch = c.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('report', NULL, 'rows', '[]'::JSONB);
    END IF;

    SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.source_row NULLS LAST, x.created_at), '[]'::JSONB)
    INTO rows_j
    FROM (
        SELECT d.id, d.source_row, d.employee_staff_id, d.employee_name, d.position_raw,
               d.branch_raw, d.account_number, d.customer_name, d.customer_contact,
               d.yesterday_deposit, d.deposit_today, d.diff_vs_yesterday, d.june30_balance,
               d.diff_vs_june30, d.month_end_balance, d.target_plan, d.row_date,
               d.warnings, d.created_at
        FROM public.deposit_customer_rows d
        WHERE d.report_id = rep.id
          AND d.branch = c.branch
          AND (p_employee_staff_id IS NULL
               OR UPPER(btrim(d.employee_staff_id)) = UPPER(btrim(p_employee_staff_id)))
        LIMIT 20000
    ) x;

    RETURN jsonb_build_object(
        'report', jsonb_build_object(
            'id', rep.id,
            'branch', rep.branch,
            'original_filename', rep.original_filename,
            'uploaded_at', rep.uploaded_at,
            'uploaded_by', rep.uploaded_by,
            'confirmed_at', rep.confirmed_at,
            'reference_status', rep.reference_status,
            'extraction_status', rep.extraction_status,
            'structured_status', rep.structured_status,
            'performance_date', rep.performance_date
        ),
        'rows', rows_j
    );
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_active_customer_rows(TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_active_customer_rows(TEXT, TEXT, TEXT) TO anon, authenticated;
