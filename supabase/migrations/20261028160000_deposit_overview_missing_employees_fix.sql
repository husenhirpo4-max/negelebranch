-- ============================================================
-- FIX: dep_overview_missing_employees treated an employee as "already in the
-- overview" whenever ANY published summary row shared his normalized ID or
-- name. But dep_active_report_overview_full only returns published rows that
-- have a non-null employee_username (DISTINCT ON employee_username collapses
-- NULL usernames into a single row). Employees such as Hussien Hirpo Boke whose
-- summary row has no matched username were therefore hidden from BOTH lists.
-- The "published" set below mirrors exactly what the overview returns, so any
-- employee not actually returned there is supplied from his real customer rows.
-- READ-ONLY. No inserts/updates; RLS and credential checks are unchanged.
-- ============================================================

CREATE OR REPLACE FUNCTION public.dep_overview_missing_employees(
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
    rep public.deposit_reports%ROWTYPE;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;

    SELECT * INTO rep FROM public.deposit_reports
    WHERE branch = c.branch AND reference_status = 'active'
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;
    IF NOT FOUND THEN RETURN; END IF;

    RETURN QUERY
    WITH shown AS (
        -- Exactly the rows dep_active_report_overview_full returns to the dashboard.
        SELECT DISTINCT ON (w.employee_username)
               public.dep_norm_key(w.employee_staff_id) AS k_id,
               public.dep_norm_key(COALESCE(NULLIF(btrim(w.employee_name_raw), ''), s.full_name)) AS k_name
        FROM public.deposit_report_rows w
        LEFT JOIN public.staff_users s ON s.username = w.employee_username
        WHERE w.report_id = rep.id
          AND w.is_published = true
          AND w.branch = c.branch
        ORDER BY w.employee_username, w.performance_date DESC NULLS LAST
    ),
    cust AS (
        SELECT public.dep_norm_key(d.employee_staff_id) AS k_id,
               public.dep_norm_key(d.employee_name) AS k_name,
               d.*
        FROM public.deposit_customer_rows d
        WHERE d.report_id = rep.id
          AND d.branch = c.branch
          AND (NULLIF(btrim(COALESCE(d.employee_staff_id, '')), '') IS NOT NULL
               OR NULLIF(btrim(COALESCE(d.employee_name, '')), '') IS NOT NULL)
    ),
    grp AS (
        SELECT COALESCE(NULLIF(k.k_id, ''), 'NAME:' || k.k_name) AS gkey,
               MAX(k.employee_staff_id) AS employee_staff_id,
               MAX(k.employee_name) AS employee_name,
               MAX(k.position_raw) AS position_raw,
               MAX(k.branch_raw) AS branch_raw,
               MAX(k.k_id) AS k_id,
               MAX(k.k_name) AS k_name,
               COUNT(DISTINCT COALESCE(k.account_number, k.id::TEXT)) AS mapped_accounts_count,
               SUM(k.deposit_today) AS deposit_balance,
               SUM(k.yesterday_deposit) AS yesterday_deposit,
               SUM(k.diff_vs_yesterday) AS diff_vs_yesterday,
               SUM(k.june30_balance) AS june30_balance,
               SUM(k.diff_vs_june30) AS diff_vs_june30,
               SUM(k.month_end_balance) AS month_end_balance,
               SUM(k.target_plan) AS target_plan,
               MAX(k.row_date) AS performance_date
        FROM cust k
        GROUP BY COALESCE(NULLIF(k.k_id, ''), 'NAME:' || k.k_name)
    )
    SELECT to_jsonb(x) FROM (
        SELECT NULL::UUID AS id,
               rep.id AS report_id,
               g.gkey AS employee_username,
               g.employee_name,
               g.employee_staff_id,
               COALESCE(g.performance_date, rep.performance_date) AS performance_date,
               g.position_raw AS position,
               g.branch_raw,
               NULL::TEXT AS region_raw,
               g.mapped_accounts_count,
               g.deposit_balance,
               g.yesterday_deposit,
               g.diff_vs_yesterday,
               g.june30_balance,
               g.diff_vs_june30,
               g.month_end_balance,
               g.target_plan,
               rep.currency, rep.amount_unit, rep.financial_year, rep.baseline_date,
               rep.original_filename, rep.performance_date AS report_date,
               true AS from_customer_file
        FROM grp g
        WHERE NOT EXISTS (
            SELECT 1 FROM shown p
            WHERE (g.k_id <> '' AND p.k_id = g.k_id)
               OR (g.k_name <> '' AND p.k_name = g.k_name)
        )
        ORDER BY g.employee_name NULLS LAST
        LIMIT 2000
    ) x;
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_overview_missing_employees(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_overview_missing_employees(TEXT, TEXT) TO anon, authenticated;
