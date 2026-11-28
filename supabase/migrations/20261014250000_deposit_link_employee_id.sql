-- ============================================================
-- DEPOSIT PERFORMANCE: LINK REPORT EMPLOYEE ID TO EMPLOYEE RECORD
-- Root cause (part 2): staff_users.staff_id is NULL for employees such as
-- "Bushura Kedir Dido", so the report's Employee ID (AIB/12953/2020) could
-- never be matched by ID. When a row is matched by a UNIQUE same-branch name
-- and the employee has no staff_id yet, the report's Employee ID is stored
-- on the employee so every later report matches by ID first.
-- An existing, different staff_id is never overwritten.
-- ============================================================

CREATE OR REPLACE FUNCTION public.dep_link_staff_id(
    p_branch TEXT,
    p_username TEXT,
    p_staff_id TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
BEGIN
    IF p_staff_id IS NULL OR btrim(p_staff_id) = '' OR p_username IS NULL THEN
        RETURN;
    END IF;
    -- Never reuse an ID already owned by someone else.
    IF EXISTS (
        SELECT 1 FROM public.staff_users s
        WHERE UPPER(btrim(s.staff_id)) = UPPER(btrim(p_staff_id))
          AND s.username <> p_username
    ) THEN
        RETURN;
    END IF;
    UPDATE public.staff_users
    SET staff_id = btrim(p_staff_id)
    WHERE username = p_username
      AND branch = p_branch
      AND (staff_id IS NULL OR btrim(staff_id) = '');
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_link_staff_id(TEXT, TEXT, TEXT) FROM PUBLIC;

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
    matched_by_name BOOLEAN;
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
        warn_v := NULL; m_username := NULL; status_v := 'unmatched';
        match_cnt := 0; matched_by_name := false;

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

        -- 1) Employee ID is the preferred key.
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

        -- 2) Fallback: unique normalized full-name match inside the same branch.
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
                matched_by_name := true;
            ELSIF match_cnt > 1 THEN
                status_v := 'ambiguous';
                warn_v := COALESCE(warn_v || '; ', '') || 'Name matches multiple employees';
            END IF;
        END IF;

        IF m_username IS NOT NULL THEN
            status_v := 'matched';
            IF matched_by_name AND sid IS NOT NULL THEN
                PERFORM public.dep_link_staff_id(r.branch, m_username, sid);
            END IF;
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
