-- ============================================================
-- DEPOSIT PERFORMANCE: employee data from the LATEST ACTIVE REPORT only.
-- No date parameters. Chain:
--   active report (branch + reference_status='active')
--     -> published rows linked to that report_id
--     -> selected employee (verified username in caller's branch)
--     -> profile fields.
-- Branch / employee authorization is enforced here (SECURITY DEFINER with
-- credential verification), never relaxed.
-- status: ok | no_active_report | report_not_processed | employee_not_in_report
-- Real database / authorization errors are RAISED (not returned as empty).
-- ============================================================

CREATE OR REPLACE FUNCTION public.dep_active_report_employee(
    p_username TEXT,
    p_password TEXT,
    p_employee_username TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    t RECORD;
    is_mgr BOOLEAN;
    target_username TEXT;
    accounts JSONB;
    active_report public.deposit_reports%ROWTYPE;
    w RECORD;
    base JSONB;
    me_start DATE;
    me_end DATE;
    month_end RECORD;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    is_mgr := c.role IN ('manager', 'super_admin');

    IF is_mgr THEN
        target_username := COALESCE(NULLIF(btrim(p_employee_username), ''), c.username);
    ELSE
        target_username := c.username; -- employees: own data only
    END IF;

    SELECT s.id, s.username, s.full_name, s.position, s.staff_id, s.branch
    INTO t
    FROM public.staff_users s
    WHERE UPPER(s.username) = UPPER(target_username)
      AND s.is_active = true AND s.deleted_at IS NULL
    LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF t.branch <> c.branch THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    SELECT COALESCE(jsonb_agg(a.acct ORDER BY a.acct), '[]'::jsonb)
    INTO accounts
    FROM (
        SELECT DISTINCT btrim(m.activity_details->>'account_number') AS acct
        FROM public.mapping_requests m
        WHERE m.branch = t.branch
          AND (m.employee_id = t.id OR m.employee_id = t.username
               OR (t.staff_id IS NOT NULL AND m.employee_id = t.staff_id))
          AND lower(m.activity_type) = 'deposit'
          AND lower(COALESCE(m.status, '')) <> 'rejected'
          AND NULLIF(btrim(COALESCE(m.activity_details->>'account_number', '')), '') IS NOT NULL
    ) a;

    base := jsonb_build_object(
        'employee_username', t.username,
        'employee_name', t.full_name,
        'staff_id', t.staff_id,
        'position', NULLIF(btrim(COALESCE(t.position, '')), ''),
        'mapped_accounts', accounts,
        'branch', t.branch
    );

    -- Latest ACTIVE report for the caller's branch (no date restriction).
    SELECT * INTO active_report FROM public.deposit_reports
    WHERE branch = t.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;

    IF NOT FOUND THEN
        RETURN base || jsonb_build_object('status', 'no_active_report');
    END IF;

    base := base || jsonb_build_object(
        'report_id', active_report.id,
        'report_performance_date', active_report.performance_date,
        'financial_year', active_report.financial_year,
        'currency', COALESCE(active_report.currency, 'ETB')
    );

    -- Employee row inside THAT report only. No fallback to older reports.
    SELECT r.performance_date, r.deposit_balance, r.june30_balance
    INTO w
    FROM public.deposit_report_rows r
    WHERE r.report_id = active_report.id
      AND r.is_published = true
      AND r.branch = t.branch
      AND r.employee_username = t.username
    ORDER BY r.performance_date DESC NULLS LAST, r.updated_at DESC
    LIMIT 1;

    IF NOT FOUND THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.deposit_report_rows r
            WHERE r.report_id = active_report.id AND r.is_published = true
        ) THEN
            RETURN base || jsonb_build_object('status', 'report_not_processed');
        END IF;
        RETURN base || jsonb_build_object('status', 'employee_not_in_report');
    END IF;

    -- Month-end balance: latest balance of the same employee inside the same
    -- active report, on/before the last day of the month of the record.
    month_end := NULL;
    IF w.performance_date IS NOT NULL THEN
        me_start := date_trunc('month', w.performance_date)::DATE;
        me_end := (date_trunc('month', w.performance_date) + INTERVAL '1 month - 1 day')::DATE;
        SELECT r.performance_date, r.deposit_balance
        INTO month_end
        FROM public.deposit_report_rows r
        WHERE r.report_id = active_report.id
          AND r.is_published = true
          AND r.branch = t.branch
          AND r.employee_username = t.username
          AND r.performance_date >= me_start
          AND r.performance_date <= me_end
          AND r.deposit_balance IS NOT NULL
        ORDER BY r.performance_date DESC
        LIMIT 1;
    END IF;

    RETURN base || jsonb_build_object(
        'status', 'ok',
        'performance_date', w.performance_date,
        'todays_deposit', w.deposit_balance,
        'june30_balance', w.june30_balance,
        'deposit_diff', CASE WHEN w.deposit_balance IS NOT NULL
                                  AND w.june30_balance IS NOT NULL
                             THEN w.deposit_balance - w.june30_balance ELSE NULL END,
        'month_end_balance', month_end.deposit_balance,
        'month_end_date', month_end.performance_date
    );
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_active_report_employee(TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_active_report_employee(TEXT, TEXT, TEXT) TO anon, authenticated;

-- Manager overview of the ACTIVE report only (no date params).
CREATE OR REPLACE FUNCTION public.dep_active_report_overview(
    p_username TEXT,
    p_password TEXT
)
RETURNS SETOF JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    rid UUID;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    SELECT id INTO rid FROM public.deposit_reports
    WHERE branch = c.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;
    IF rid IS NULL THEN RETURN; END IF;

    RETURN QUERY
    SELECT to_jsonb(x) FROM (
        SELECT DISTINCT ON (w.employee_username)
               w.id, w.report_id, w.employee_username, s.full_name AS employee_name,
               w.employee_staff_id, w.performance_date, w.deposit_balance, w.june30_balance,
               CASE WHEN w.deposit_balance IS NOT NULL AND w.june30_balance IS NOT NULL
                    THEN w.deposit_balance - w.june30_balance ELSE NULL END AS difference,
               rp.currency, rp.amount_unit, rp.financial_year, rp.baseline_date
        FROM public.deposit_report_rows w
        JOIN public.deposit_reports rp ON rp.id = w.report_id
        LEFT JOIN public.staff_users s ON s.username = w.employee_username
        WHERE w.report_id = rid
          AND w.is_published = true
          AND rp.branch = c.branch
          AND w.branch = c.branch
        ORDER BY w.employee_username, w.performance_date DESC NULLS LAST
        LIMIT 2000
    ) x;
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_active_report_overview(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_active_report_overview(TEXT, TEXT) TO anon, authenticated;
