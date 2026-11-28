-- ============================================================
-- DEPOSIT PERFORMANCE: STRUCTURED RECORDS FOR THE ACTIVE REPORT
-- Root cause fixed: the saved reference document (e.g. IMG_3685.jpeg) was
-- active, but nothing ever wrote employee rows for it, so
-- deposit_report_rows had 0 rows and the dashboard could only report
-- "report not processed".
--
-- dep_save_active_rows: the Branch Manager reviews values read from the saved
-- document and saves them against the EXISTING active report (no re-upload).
-- Each row is matched to an employee of the report's branch (staff id first,
-- then a unique name match inside the same branch). Only matched rows with a
-- deposit balance are published; everything else is stored but flagged for
-- review. Missing values stay NULL (never coerced to zero).
-- Authorization is credential-checked inside the function (branch manager of
-- the report's branch only). RLS and private storage are unchanged.
-- ============================================================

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
    match_cnt INT;
    m_username TEXT;
    m_branch TEXT;
    status_v TEXT;
    warn_v TEXT;
    row_date DATE;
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
        dep := NULL; base := NULL; warn_v := NULL;
        m_username := NULL; m_branch := NULL; status_v := 'unmatched'; match_cnt := 0;

        IF sid IS NULL AND nm = '' THEN CONTINUE; END IF;

        BEGIN
            IF NULLIF(btrim(COALESCE(item->>'deposit_balance', '')), '') IS NOT NULL THEN
                dep := (item->>'deposit_balance')::NUMERIC(20, 2);
            END IF;
        EXCEPTION WHEN OTHERS THEN
            warn_v := 'Unreadable deposit balance';
        END;
        BEGIN
            IF NULLIF(btrim(COALESCE(item->>'june30_balance', '')), '') IS NOT NULL THEN
                base := (item->>'june30_balance')::NUMERIC(20, 2);
            END IF;
        EXCEPTION WHEN OTHERS THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Unreadable June 30 balance';
        END;

        IF sid IS NOT NULL THEN
            SELECT count(*) INTO match_cnt FROM public.staff_users s
            WHERE s.is_active = true AND s.deleted_at IS NULL
              AND s.branch = r.branch
              AND (UPPER(s.staff_id) = UPPER(sid) OR UPPER(s.username) = UPPER(sid));
            IF match_cnt = 1 THEN
                SELECT s.username, s.branch INTO m_username, m_branch FROM public.staff_users s
                WHERE s.is_active = true AND s.deleted_at IS NULL
                  AND s.branch = r.branch
                  AND (UPPER(s.staff_id) = UPPER(sid) OR UPPER(s.username) = UPPER(sid))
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
                SELECT s.username, s.branch INTO m_username, m_branch FROM public.staff_users s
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
        IF base IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'June 30 baseline unavailable';
        END IF;

        INSERT INTO public.deposit_report_rows (
            report_id, branch, employee_username, employee_staff_id, employee_name_raw,
            performance_date, deposit_balance, june30_balance, match_status, warnings,
            is_published
        ) VALUES (
            p_report_id, r.branch, CASE WHEN status_v = 'matched' THEN m_username ELSE NULL END,
            sid, COALESCE(NULLIF(nm, ''), COALESCE(sid, 'Unknown')),
            row_date, dep, base, status_v, warn_v,
            (status_v = 'matched' AND dep IS NOT NULL)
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

    RETURN jsonb_build_object(
        'rows', inserted,
        'published', published,
        'flagged', flagged
    );
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_save_active_rows(TEXT, TEXT, UUID, DATE, DATE, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dep_save_active_rows(TEXT, TEXT, UUID, DATE, DATE, JSONB) TO anon, authenticated;
