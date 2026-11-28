-- Full-column manager overview of the ACTIVE published report. Returns every
-- extracted column exactly as stored (no recalculation, no substitution).
CREATE OR REPLACE FUNCTION public.dep_active_report_overview_full(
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
               w.id, w.report_id, w.employee_username,
               COALESCE(NULLIF(btrim(w.employee_name_raw), ''), s.full_name) AS employee_name,
               w.employee_staff_id,
               w.performance_date,
               w.position_raw AS position,
               w.branch_raw,
               w.region_raw,
               w.mapped_accounts_count,
               w.deposit_balance,
               w.yesterday_deposit,
               w.diff_vs_yesterday,
               w.june30_balance,
               w.diff_vs_june30,
               w.month_end_balance,
               w.target_plan,
               rp.currency, rp.amount_unit, rp.financial_year, rp.baseline_date,
               rp.original_filename, rp.performance_date AS report_date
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

REVOKE ALL ON FUNCTION public.dep_active_report_overview_full(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_active_report_overview_full(TEXT, TEXT) TO anon, authenticated;
