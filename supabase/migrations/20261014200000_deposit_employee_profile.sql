-- ============================================================
-- DEPOSIT PERFORMANCE: EMPLOYEE PROFILE (read-only aggregation)
-- Returns Name, Position, Mapped Accounts and the latest saved deposit
-- figures for ONE employee, using data that already exists:
--   staff_users, mapping_requests (activity "Deposit"), deposit_report_rows.
-- Access is enforced here: a manager may read employees of their own branch;
-- any other caller may only read their own profile.
-- Nothing is invented: missing values are returned as NULL / empty list.
-- ============================================================

CREATE OR REPLACE FUNCTION public.dep_employee_profile(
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
    latest RECORD;
    month_end RECORD;
    active_report public.deposit_reports%ROWTYPE;
    me_start DATE;
    me_end DATE;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    is_mgr := c.role IN ('manager', 'super_admin');

    IF is_mgr THEN
        target_username := COALESCE(NULLIF(btrim(p_employee_username), ''), c.username);
    ELSE
        -- Non-managers can only ever read their own profile.
        target_username := c.username;
    END IF;

    SELECT s.id, s.username, s.full_name, s.position, s.staff_id, s.branch
    INTO t
    FROM public.staff_users s
    WHERE UPPER(s.username) = UPPER(target_username)
      AND s.is_active = true AND s.deleted_at IS NULL
    LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF t.branch <> c.branch THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    -- Mapped accounts: distinct account numbers from the employee's Deposit
    -- mapping submissions (rejected ones excluded).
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

    -- Active reference of the branch (if any); rows are read from it first.
    SELECT * INTO active_report FROM public.deposit_reports
    WHERE branch = t.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;

    -- Latest saved deposit record for this employee: prefer the active
    -- reference; otherwise the newest published record of the branch.
    SELECT w.performance_date, w.deposit_balance, w.june30_balance, w.report_id,
           rp.currency, rp.financial_year
    INTO latest
    FROM public.deposit_report_rows w
    JOIN public.deposit_reports rp ON rp.id = w.report_id
    WHERE w.is_published = true
      AND rp.branch = t.branch
      AND w.branch = t.branch
      AND w.employee_username = t.username
    ORDER BY (CASE WHEN active_report.id IS NOT NULL AND w.report_id = active_report.id
                   THEN 0 ELSE 1 END),
             w.performance_date DESC NULLS LAST
    LIMIT 1;

    -- Month-end balance: the latest saved balance on or before the last day of
    -- the month of the latest record's performance date.
    IF latest.performance_date IS NOT NULL THEN
        me_start := date_trunc('month', latest.performance_date)::DATE;
        me_end := (date_trunc('month', latest.performance_date) + INTERVAL '1 month - 1 day')::DATE;
        SELECT w.performance_date, w.deposit_balance
        INTO month_end
        FROM public.deposit_report_rows w
        JOIN public.deposit_reports rp ON rp.id = w.report_id
        WHERE w.is_published = true
          AND rp.branch = t.branch
          AND w.employee_username = t.username
          AND w.performance_date >= me_start
          AND w.performance_date <= me_end
          AND w.deposit_balance IS NOT NULL
        ORDER BY w.performance_date DESC
        LIMIT 1;
    END IF;

    RETURN jsonb_build_object(
        'employee_username', t.username,
        'employee_name', t.full_name,
        'staff_id', t.staff_id,
        'position', NULLIF(btrim(COALESCE(t.position, '')), ''),
        'mapped_accounts', accounts,
        'performance_date', latest.performance_date,
        'todays_deposit', latest.deposit_balance,
        'june30_balance', latest.june30_balance,
        'deposit_diff', CASE WHEN latest.deposit_balance IS NOT NULL
                                  AND latest.june30_balance IS NOT NULL
                             THEN latest.deposit_balance - latest.june30_balance
                             ELSE NULL END,
        'month_end_balance', month_end.deposit_balance,
        'month_end_date', month_end.performance_date,
        'currency', COALESCE(latest.currency, active_report.currency, 'ETB'),
        'financial_year', COALESCE(latest.financial_year, active_report.financial_year),
        'branch', t.branch
    );
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_employee_profile(TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_employee_profile(TEXT, TEXT, TEXT) TO anon, authenticated;
