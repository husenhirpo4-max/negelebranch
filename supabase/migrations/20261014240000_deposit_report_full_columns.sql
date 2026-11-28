-- ============================================================
-- DEPOSIT PERFORMANCE: STORE EVERY COLUMN OF THE UPLOADED REPORT
-- The uploaded report (Employee ID, Employee Name, Position, Branch, Region,
-- Number Of Mapped Account, Outstanding Deposit-Yesterday, Outstanding
-- Deposit_Today, Deposit Difference Today_Vs_Yesterday, Account Junebalance,
-- Deposit Difference Today_vs_June30, Account Balance AtMonthEnd, Target Plan,
-- Date) is the authoritative source. Previously only deposit/june30 were
-- stored, so the dashboard borrowed the rest from unrelated tables.
-- New columns are nullable: missing values stay NULL, never zero.
-- ============================================================

ALTER TABLE public.deposit_report_rows
    ADD COLUMN IF NOT EXISTS position_raw TEXT,
    ADD COLUMN IF NOT EXISTS branch_raw TEXT,
    ADD COLUMN IF NOT EXISTS region_raw TEXT,
    ADD COLUMN IF NOT EXISTS mapped_accounts_count INTEGER,
    ADD COLUMN IF NOT EXISTS yesterday_deposit NUMERIC(20, 2),
    ADD COLUMN IF NOT EXISTS diff_vs_yesterday NUMERIC(20, 2),
    ADD COLUMN IF NOT EXISTS diff_vs_june30 NUMERIC(20, 2),
    ADD COLUMN IF NOT EXISTS month_end_balance NUMERIC(20, 2),
    ADD COLUMN IF NOT EXISTS target_plan NUMERIC(20, 2);

-- Safe numeric parse: NULL for empty / unreadable (never coerced to zero).
CREATE OR REPLACE FUNCTION public.dep_try_numeric(p_text TEXT)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $func$
DECLARE
    s TEXT := btrim(COALESCE(p_text, ''));
BEGIN
    IF s = '' OR s = '-' THEN RETURN NULL; END IF;
    RETURN s::NUMERIC;
EXCEPTION WHEN OTHERS THEN
    RETURN NULL;
END;
$func$;

CREATE OR REPLACE FUNCTION public.dep_save_active_rows(
    p_username TEXT,
    p_password TEXT,
    p_report_id UUID,
    p_performance_date DATE,
    p_baseline_date DATE,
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
    sid TEXT;
    nm TEXT;
    dep NUMERIC(20, 2);
    base NUMERIC(20, 2);
    yday NUMERIC(20, 2);
    d_yday NUMERIC(20, 2);
    d_j30 NUMERIC(20, 2);
    m_end NUMERIC(20, 2);
    tgt NUMERIC(20, 2);
    mapped INTEGER;
    pos_v TEXT;
    br_v TEXT;
    reg_v TEXT;
    item_date DATE;
    match_cnt INT;
    m_username TEXT;
    status_v TEXT;
    warn_v TEXT;
    row_date DATE;
    raw_txt TEXT;
    inserted INT := 0;
    published INT := 0;
    flagged INT := 0;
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

    row_date := COALESCE(p_performance_date, r.performance_date);

    UPDATE public.deposit_reports
    SET performance_date = COALESCE(p_performance_date, performance_date),
        baseline_date = COALESCE(p_baseline_date, baseline_date),
        updated_at = now()
    WHERE id = p_report_id;

    DELETE FROM public.deposit_report_rows WHERE report_id = p_report_id;

    FOR item IN SELECT * FROM jsonb_array_elements(p_rows) LOOP
        sid := NULLIF(btrim(COALESCE(item->>'employee_staff_id', '')), '');
        nm := btrim(COALESCE(item->>'employee_name', ''));
        warn_v := NULL; m_username := NULL; status_v := 'unmatched'; match_cnt := 0;

        IF sid IS NULL AND nm = '' THEN CONTINUE; END IF;

        dep := public.dep_try_numeric(item->>'deposit_balance');
        base := public.dep_try_numeric(item->>'june30_balance');
        yday := public.dep_try_numeric(item->>'yesterday_deposit');
        d_yday := public.dep_try_numeric(item->>'diff_vs_yesterday');
        d_j30 := public.dep_try_numeric(item->>'diff_vs_june30');
        m_end := public.dep_try_numeric(item->>'month_end_balance');
        tgt := public.dep_try_numeric(item->>'target_plan');
        raw_txt := btrim(COALESCE(item->>'mapped_accounts', ''));
        mapped := CASE WHEN raw_txt ~ '^\d+$' THEN raw_txt::INTEGER ELSE NULL END;
        pos_v := NULLIF(btrim(COALESCE(item->>'position', '')), '');
        br_v := NULLIF(btrim(COALESCE(item->>'branch', '')), '');
        reg_v := NULLIF(btrim(COALESCE(item->>'region', '')), '');

        item_date := NULL;
        raw_txt := btrim(COALESCE(item->>'row_date', ''));
        IF raw_txt ~ '^\d{4}-\d{2}-\d{2}$' THEN
            BEGIN
                item_date := raw_txt::DATE;
            EXCEPTION WHEN OTHERS THEN
                item_date := NULL;
            END;
        END IF;

        IF NULLIF(btrim(COALESCE(item->>'deposit_balance', '')), '') IS NOT NULL AND dep IS NULL THEN
            warn_v := 'Unreadable deposit balance';
        END IF;
        IF NULLIF(btrim(COALESCE(item->>'june30_balance', '')), '') IS NOT NULL AND base IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable June 30 balance';
        END IF;
        IF NULLIF(btrim(COALESCE(item->>'diff_vs_june30', '')), '') IS NOT NULL AND d_j30 IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable June 30 difference';
        END IF;
        IF NULLIF(btrim(COALESCE(item->>'month_end_balance', '')), '') IS NOT NULL AND m_end IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable month-end balance';
        END IF;
        IF NULLIF(btrim(COALESCE(item->>'target_plan', '')), '') IS NOT NULL AND tgt IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable target plan';
        END IF;
        IF NULLIF(btrim(COALESCE(item->>'mapped_accounts', '')), '') IS NOT NULL AND mapped IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable mapped accounts';
        END IF;

        -- Employee ID is the preferred key; name is only a unique same-branch fallback.
        IF sid IS NOT NULL THEN
            SELECT count(*) INTO match_cnt FROM public.staff_users s
            WHERE s.is_active = true AND s.deleted_at IS NULL
              AND s.branch = r.branch
              AND (UPPER(btrim(s.staff_id)) = UPPER(sid) OR UPPER(s.username) = UPPER(sid));
            IF match_cnt = 1 THEN
                SELECT s.username INTO m_username FROM public.staff_users s
                WHERE s.is_active = true AND s.deleted_at IS NULL
                  AND s.branch = r.branch
                  AND (UPPER(btrim(s.staff_id)) = UPPER(sid) OR UPPER(s.username) = UPPER(sid))
                LIMIT 1;
            ELSIF match_cnt > 1 THEN
                status_v := 'ambiguous';
                warn_v := COALESCE(warn_v || '; ', '') || 'Employee ID matches multiple employees';
            END IF;
        END IF;

        IF m_username IS NULL AND status_v <> 'ambiguous' AND nm <> '' THEN
            SELECT count(*) INTO match_cnt FROM public.staff_users s
            WHERE s.is_active = true AND s.deleted_at IS NULL
              AND s.branch = r.branch
              AND regexp_replace(UPPER(btrim(s.full_name)), '\s+', ' ', 'g')
                  = regexp_replace(UPPER(nm), '\s+', ' ', 'g');
            IF match_cnt = 1 THEN
                SELECT s.username INTO m_username FROM public.staff_users s
                WHERE s.is_active = true AND s.deleted_at IS NULL
                  AND s.branch = r.branch
                  AND regexp_replace(UPPER(btrim(s.full_name)), '\s+', ' ', 'g')
                      = regexp_replace(UPPER(nm), '\s+', ' ', 'g')
                LIMIT 1;
            ELSIF match_cnt > 1 THEN
                status_v := 'ambiguous';
                warn_v := COALESCE(warn_v || '; ', '') || 'Name matches multiple employees';
            END IF;
        END IF;

        IF m_username IS NOT NULL THEN
            status_v := 'matched';
        ELSIF status_v = 'unmatched' THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Employee not found in this branch';
        END IF;

        IF dep IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Missing deposit balance';
        END IF;

        INSERT INTO public.deposit_report_rows (
            report_id, branch, employee_username, employee_staff_id, employee_name_raw,
            performance_date, deposit_balance, june30_balance, match_status, warnings,
            is_published, position_raw, branch_raw, region_raw, mapped_accounts_count,
            yesterday_deposit, diff_vs_yesterday, diff_vs_june30, month_end_balance, target_plan
        ) VALUES (
            p_report_id, r.branch, CASE WHEN status_v = 'matched' THEN m_username ELSE NULL END,
            sid, COALESCE(NULLIF(nm, ''), COALESCE(sid, 'Unknown')),
            COALESCE(item_date, row_date), dep, base, status_v, warn_v,
            (status_v = 'matched' AND dep IS NOT NULL),
            pos_v, br_v, reg_v, mapped, yday, d_yday, d_j30, m_end, tgt
        );
        inserted := inserted + 1;
        IF status_v = 'matched' AND dep IS NOT NULL THEN
            published := published + 1;
        ELSE
            flagged := flagged + 1;
        END IF;
    END LOOP;

    UPDATE public.deposit_reports
    SET structured_status = CASE WHEN published > 0 THEN 'available' ELSE 'not_available' END,
        extraction_status = 'pending_review',
        extraction_notes = inserted::TEXT || ' rows saved; ' || published::TEXT
                           || ' linked to employees; ' || flagged::TEXT || ' need review',
        updated_at = now()
    WHERE id = p_report_id;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (p_report_id, 'rows_saved', c.username,
            inserted::TEXT || ' rows, ' || published::TEXT || ' published, ' || flagged::TEXT || ' flagged');

    RETURN jsonb_build_object('rows', inserted, 'published', published, 'flagged', flagged);
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_save_active_rows(TEXT, TEXT, UUID, DATE, DATE, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_save_active_rows(TEXT, TEXT, UUID, DATE, DATE, JSONB) TO anon, authenticated;

-- Employee profile: every field comes from the employee's row in the latest
-- ACTIVE report of their branch. Only the employee identity (matched by ID) and
-- authorization come from staff_users. Nothing is borrowed from other tables.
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
    active_report public.deposit_reports%ROWTYPE;
    w public.deposit_report_rows%ROWTYPE;
    base JSONB;
    diff_v NUMERIC;
    diff_src TEXT;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    is_mgr := c.role IN ('manager', 'super_admin');

    IF is_mgr THEN
        target_username := COALESCE(NULLIF(btrim(p_employee_username), ''), c.username);
    ELSE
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

    base := jsonb_build_object(
        'employee_username', t.username,
        'employee_name', t.full_name,
        'staff_id', t.staff_id,
        'position', NULLIF(btrim(COALESCE(t.position, '')), ''),
        'branch', t.branch
    );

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
        'currency', COALESCE(active_report.currency, 'ETB'),
        'report_filename', active_report.original_filename
    );

    SELECT * INTO w
    FROM public.deposit_report_rows r
    WHERE r.report_id = active_report.id
      AND r.is_published = true
      AND r.branch = t.branch
      AND r.employee_username = t.username
    ORDER BY r.updated_at DESC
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

    -- Reported difference is authoritative; compute only if absent and both
    -- balances exist.
    IF w.diff_vs_june30 IS NOT NULL THEN
        diff_v := w.diff_vs_june30; diff_src := 'report';
    ELSIF w.deposit_balance IS NOT NULL AND w.june30_balance IS NOT NULL THEN
        diff_v := w.deposit_balance - w.june30_balance; diff_src := 'calculated';
    ELSE
        diff_v := NULL; diff_src := NULL;
    END IF;

    RETURN base || jsonb_build_object(
        'status', 'ok',
        'employee_name', COALESCE(NULLIF(btrim(w.employee_name_raw), ''), t.full_name),
        'position', COALESCE(w.position_raw, NULLIF(btrim(COALESCE(t.position, '')), '')),
        'report_branch', w.branch_raw,
        'report_region', w.region_raw,
        'performance_date', w.performance_date,
        'mapped_accounts_count', w.mapped_accounts_count,
        'yesterday_deposit', w.yesterday_deposit,
        'todays_deposit', w.deposit_balance,
        'june30_balance', w.june30_balance,
        'deposit_diff', diff_v,
        'deposit_diff_source', diff_src,
        'month_end_balance', w.month_end_balance,
        'target_plan', w.target_plan
    );
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_active_report_employee(TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_active_report_employee(TEXT, TEXT, TEXT) TO anon, authenticated;

-- Manager overview of the ACTIVE report only (no date params). Returns the
-- report's own values; the difference uses the reported column when present.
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
               w.id, w.report_id, w.employee_username,
               COALESCE(NULLIF(btrim(w.employee_name_raw), ''), s.full_name) AS employee_name,
               w.employee_staff_id, w.performance_date, w.deposit_balance, w.june30_balance,
               w.position_raw AS position, w.mapped_accounts_count,
               w.month_end_balance, w.target_plan,
               COALESCE(
                   w.diff_vs_june30,
                   CASE WHEN w.deposit_balance IS NOT NULL AND w.june30_balance IS NOT NULL
                        THEN w.deposit_balance - w.june30_balance ELSE NULL END
               ) AS difference,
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
