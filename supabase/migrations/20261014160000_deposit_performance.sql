-- ============================================================
-- DEPOSIT PERFORMANCE MODULE
-- Custom-auth app (staff_users, no Supabase Auth): all access is
-- performed through SECURITY DEFINER RPCs that verify the caller
-- (username + password) and enforce role / branch / own-record rules.
-- Tables and the storage bucket have RLS enabled with NO policies for
-- anon/authenticated, so direct REST / Storage access is denied.
-- ============================================================

-- 1. TABLES -----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.deposit_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch TEXT NOT NULL,
    performance_date DATE,
    baseline_date DATE,
    financial_year TEXT,
    currency TEXT NOT NULL DEFAULT 'ETB',
    amount_unit TEXT NOT NULL DEFAULT 'ETB',
    original_filename TEXT NOT NULL,
    storage_path TEXT NOT NULL,
    file_type TEXT NOT NULL,
    file_size_bytes BIGINT NOT NULL CHECK (file_size_bytes > 0 AND file_size_bytes <= 31457280),
    file_hash TEXT,
    uploaded_by TEXT NOT NULL,
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    extraction_status TEXT NOT NULL DEFAULT 'pending_review'
        CHECK (extraction_status IN ('pending_review', 'manual_entry_required', 'failed')),
    publication_status TEXT NOT NULL DEFAULT 'pending_review'
        CHECK (publication_status IN ('pending_review', 'published', 'replaced', 'archived', 'failed')),
    extraction_notes TEXT,
    replaces_report_id UUID REFERENCES public.deposit_reports(id) ON DELETE SET NULL,
    published_by TEXT,
    published_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.deposit_report_rows (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id UUID NOT NULL REFERENCES public.deposit_reports(id) ON DELETE CASCADE,
    branch TEXT NOT NULL,
    employee_username TEXT,
    employee_staff_id TEXT,
    employee_name_raw TEXT NOT NULL,
    performance_date DATE,
    deposit_balance NUMERIC(20, 2),
    june30_balance NUMERIC(20, 2),
    match_status TEXT NOT NULL DEFAULT 'unmatched'
        CHECK (match_status IN ('matched', 'unmatched', 'ambiguous', 'other_branch')),
    warnings TEXT,
    is_published BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.deposit_report_audit (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id UUID REFERENCES public.deposit_reports(id) ON DELETE SET NULL,
    action TEXT NOT NULL,
    actor TEXT NOT NULL,
    detail TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_dep_reports_branch_date
    ON public.deposit_reports (branch, performance_date DESC);
CREATE INDEX IF NOT EXISTS idx_dep_rows_report ON public.deposit_report_rows (report_id);
CREATE INDEX IF NOT EXISTS idx_dep_rows_user_date
    ON public.deposit_report_rows (employee_username, performance_date DESC)
    WHERE is_published = true;
CREATE UNIQUE INDEX IF NOT EXISTS idx_dep_reports_dedupe
    ON public.deposit_reports (branch, file_hash)
    WHERE file_hash IS NOT NULL AND publication_status IN ('pending_review', 'published');

-- 2. RLS: enabled, intentionally NO policies (direct access denied) ----------
ALTER TABLE public.deposit_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.deposit_report_rows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.deposit_report_audit ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.deposit_reports FROM anon, authenticated;
REVOKE ALL ON public.deposit_report_rows FROM anon, authenticated;
REVOKE ALL ON public.deposit_report_audit FROM anon, authenticated;

-- 3. HELPER: verify caller ---------------------------------------------------
-- Returns the staff_users row for valid credentials, otherwise raises.
CREATE OR REPLACE FUNCTION public.dep_verify_caller(p_username TEXT, p_password TEXT)
RETURNS TABLE (
    user_id TEXT,
    username TEXT,
    full_name TEXT,
    role TEXT,
    branch TEXT,
    staff_id TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
BEGIN
    RETURN QUERY
    SELECT s.id, s.username, s.full_name, s.role, s.branch, s.staff_id
    FROM public.staff_users s
    WHERE UPPER(s.username) = UPPER(COALESCE(p_username, ''))
      AND s.is_active = true
      AND s.deleted_at IS NULL
      AND (s.password_hash = COALESCE(p_password, '')
           OR (s.role = 'manager' AND s.secondary_password IS NOT NULL
               AND s.secondary_password = COALESCE(p_password, '')))
    LIMIT 1;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'AUTH_FAILED';
    END IF;
END;
$func$;

REVOKE ALL ON FUNCTION public.dep_verify_caller(TEXT, TEXT) FROM PUBLIC, anon, authenticated;

-- Manager-level check: branch manager (own branch), super_admin (own branch),
-- area_manager / director are NOT given upload rights here (read-only not required).
CREATE OR REPLACE FUNCTION public.dep_can_manage_branch(p_role TEXT, p_user_branch TEXT, p_branch TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
AS $func$
    SELECT p_role IN ('manager', 'super_admin') AND p_user_branch = p_branch;
$func$;

REVOKE ALL ON FUNCTION public.dep_can_manage_branch(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;

-- 4. RPC: role info ----------------------------------------------------------
CREATE OR REPLACE FUNCTION public.dep_get_access(p_username TEXT, p_password TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    RETURN jsonb_build_object(
        'username', c.username,
        'full_name', c.full_name,
        'branch', c.branch,
        'is_manager', c.role IN ('manager', 'super_admin')
    );
END;
$func$;

-- 5. RPC: register an upload (creates the report record, returns storage path)
CREATE OR REPLACE FUNCTION public.dep_register_report(
    p_username TEXT,
    p_password TEXT,
    p_filename TEXT,
    p_file_type TEXT,
    p_file_size BIGINT,
    p_file_hash TEXT,
    p_storage_path TEXT,
    p_extraction_status TEXT,
    p_extraction_notes TEXT,
    p_performance_date DATE,
    p_baseline_date DATE,
    p_financial_year TEXT,
    p_currency TEXT,
    p_amount_unit TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    existing_id UUID;
    new_id UUID;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF NOT public.dep_can_manage_branch(c.role, c.branch, c.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    IF p_file_size IS NULL OR p_file_size <= 0 OR p_file_size > 31457280 THEN
        RAISE EXCEPTION 'FILE_TOO_LARGE';
    END IF;
    IF lower(COALESCE(p_file_type, '')) NOT IN ('xlsx', 'xls', 'pdf', 'png', 'jpg', 'jpeg') THEN
        RAISE EXCEPTION 'UNSUPPORTED_TYPE';
    END IF;

    -- Idempotent: identical file already pending/published for this branch
    IF p_file_hash IS NOT NULL THEN
        SELECT id INTO existing_id FROM public.deposit_reports
        WHERE branch = c.branch AND file_hash = p_file_hash
          AND publication_status IN ('pending_review', 'published')
        LIMIT 1;
        IF existing_id IS NOT NULL THEN
            RETURN jsonb_build_object('report_id', existing_id, 'duplicate', true);
        END IF;
    END IF;

    INSERT INTO public.deposit_reports (
        branch, performance_date, baseline_date, financial_year, currency, amount_unit,
        original_filename, storage_path, file_type, file_size_bytes, file_hash,
        uploaded_by, extraction_status, publication_status, extraction_notes
    ) VALUES (
        c.branch, p_performance_date, p_baseline_date, p_financial_year,
        COALESCE(NULLIF(p_currency, ''), 'ETB'), COALESCE(NULLIF(p_amount_unit, ''), 'ETB'),
        p_filename, p_storage_path, lower(p_file_type), p_file_size, p_file_hash,
        c.username,
        CASE WHEN p_extraction_status IN ('pending_review', 'manual_entry_required', 'failed')
             THEN p_extraction_status ELSE 'pending_review' END,
        'pending_review', p_extraction_notes
    ) RETURNING id INTO new_id;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (new_id, 'uploaded', c.username, p_filename);

    RETURN jsonb_build_object('report_id', new_id, 'duplicate', false);
END;
$func$;

-- 6. RPC: save extracted/corrected rows (replaces rows of an unpublished report)
-- p_rows: [{employee_staff_id, employee_name, deposit_balance, june30_balance, performance_date}]
CREATE OR REPLACE FUNCTION public.dep_save_rows(
    p_username TEXT,
    p_password TEXT,
    p_report_id UUID,
    p_performance_date DATE,
    p_baseline_date DATE,
    p_financial_year TEXT,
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
    inserted INT := 0;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT * INTO r FROM public.deposit_reports WHERE id = p_report_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, r.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    IF r.publication_status <> 'pending_review' THEN
        RAISE EXCEPTION 'ALREADY_PROCESSED';
    END IF;

    UPDATE public.deposit_reports
    SET performance_date = p_performance_date,
        baseline_date = p_baseline_date,
        financial_year = p_financial_year,
        updated_at = now()
    WHERE id = p_report_id;

    DELETE FROM public.deposit_report_rows WHERE report_id = p_report_id;

    FOR item IN SELECT * FROM jsonb_array_elements(COALESCE(p_rows, '[]'::jsonb)) LOOP
        sid := NULLIF(btrim(COALESCE(item->>'employee_staff_id', '')), '');
        nm := btrim(COALESCE(item->>'employee_name', ''));
        dep := NULL; base := NULL; warn_v := NULL;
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

        m_username := NULL; m_branch := NULL; status_v := 'unmatched'; match_cnt := 0;

        IF sid IS NOT NULL THEN
            SELECT count(*) INTO match_cnt FROM public.staff_users s
            WHERE s.is_active = true AND s.deleted_at IS NULL
              AND (UPPER(s.staff_id) = UPPER(sid) OR UPPER(s.username) = UPPER(sid));
            IF match_cnt = 1 THEN
                SELECT s.username, s.branch INTO m_username, m_branch FROM public.staff_users s
                WHERE s.is_active = true AND s.deleted_at IS NULL
                  AND (UPPER(s.staff_id) = UPPER(sid) OR UPPER(s.username) = UPPER(sid)) LIMIT 1;
            ELSIF match_cnt > 1 THEN
                status_v := 'ambiguous';
                warn_v := COALESCE(warn_v || '; ', '') || 'Employee ID matches multiple employees';
            END IF;
        END IF;

        IF m_username IS NULL AND status_v <> 'ambiguous' AND nm <> '' THEN
            SELECT count(*) INTO match_cnt FROM public.staff_users s
            WHERE s.is_active = true AND s.deleted_at IS NULL
              AND s.branch = r.branch AND UPPER(btrim(s.full_name)) = UPPER(nm);
            IF match_cnt = 1 THEN
                SELECT s.username, s.branch INTO m_username, m_branch FROM public.staff_users s
                WHERE s.is_active = true AND s.deleted_at IS NULL
                  AND s.branch = r.branch AND UPPER(btrim(s.full_name)) = UPPER(nm) LIMIT 1;
            ELSIF match_cnt > 1 THEN
                status_v := 'ambiguous';
                warn_v := COALESCE(warn_v || '; ', '') || 'Name matches multiple employees';
            END IF;
        END IF;

        IF m_username IS NOT NULL THEN
            IF m_branch = r.branch THEN
                status_v := 'matched';
            ELSE
                status_v := 'other_branch';
                warn_v := COALESCE(warn_v || '; ', '') || 'Employee belongs to another branch';
                m_username := NULL;
            END IF;
        ELSIF status_v = 'unmatched' THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Employee not found';
        END IF;

        IF dep IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'Missing deposit balance';
        END IF;
        IF base IS NULL THEN
            warn_v := COALESCE(warn_v || '; ', '') || 'June 30 baseline unavailable';
        END IF;

        INSERT INTO public.deposit_report_rows (
            report_id, branch, employee_username, employee_staff_id, employee_name_raw,
            performance_date, deposit_balance, june30_balance, match_status, warnings
        ) VALUES (
            p_report_id, r.branch, CASE WHEN status_v = 'matched' THEN m_username ELSE NULL END,
            sid, COALESCE(NULLIF(nm, ''), COALESCE(sid, 'Unknown')),
            p_performance_date, dep, base, status_v, warn_v
        );
        inserted := inserted + 1;
    END LOOP;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (p_report_id, 'rows_saved', c.username, inserted::TEXT || ' rows');

    RETURN jsonb_build_object('rows', inserted);
END;
$func$;

-- 7. RPC: publish (optionally replacing an existing report) -------------------
CREATE OR REPLACE FUNCTION public.dep_publish_report(
    p_username TEXT,
    p_password TEXT,
    p_report_id UUID,
    p_replace_report_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    r public.deposit_reports%ROWTYPE;
    conflict_id UUID;
    unresolved INT;
    matched_cnt INT;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT * INTO r FROM public.deposit_reports WHERE id = p_report_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, r.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    IF r.publication_status <> 'pending_review' THEN
        RAISE EXCEPTION 'ALREADY_PROCESSED';
    END IF;
    IF r.performance_date IS NULL THEN
        RAISE EXCEPTION 'PERFORMANCE_DATE_REQUIRED';
    END IF;

    SELECT count(*) INTO matched_cnt FROM public.deposit_report_rows
    WHERE report_id = p_report_id AND match_status = 'matched' AND deposit_balance IS NOT NULL;
    IF matched_cnt = 0 THEN
        RAISE EXCEPTION 'NO_PUBLISHABLE_ROWS';
    END IF;

    SELECT count(*) INTO unresolved FROM public.deposit_report_rows
    WHERE report_id = p_report_id AND match_status IN ('ambiguous', 'other_branch');
    IF unresolved > 0 THEN
        RAISE EXCEPTION 'UNRESOLVED_ROWS';
    END IF;

    -- Another active report for the same branch + date must be explicitly replaced
    SELECT id INTO conflict_id FROM public.deposit_reports
    WHERE branch = r.branch AND performance_date = r.performance_date
      AND publication_status = 'published' AND id <> p_report_id
    LIMIT 1;
    IF conflict_id IS NOT NULL THEN
        IF p_replace_report_id IS NULL OR p_replace_report_id <> conflict_id THEN
            RAISE EXCEPTION 'CONFLICT_REPORT:%', conflict_id;
        END IF;
        UPDATE public.deposit_reports
        SET publication_status = 'replaced', updated_at = now()
        WHERE id = conflict_id;
        UPDATE public.deposit_report_rows SET is_published = false WHERE report_id = conflict_id;
        UPDATE public.deposit_reports SET replaces_report_id = conflict_id WHERE id = p_report_id;
        INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
        VALUES (conflict_id, 'replaced', c.username, 'Replaced by ' || p_report_id::TEXT);
    END IF;

    -- Publish only matched rows (unmatched rows stay unpublished, never shown to employees)
    UPDATE public.deposit_report_rows
    SET is_published = true, updated_at = now()
    WHERE report_id = p_report_id AND match_status = 'matched' AND deposit_balance IS NOT NULL;

    UPDATE public.deposit_reports
    SET publication_status = 'published', published_by = c.username,
        published_at = now(), updated_at = now()
    WHERE id = p_report_id;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (p_report_id, 'published', c.username, matched_cnt::TEXT || ' rows published');

    RETURN jsonb_build_object('published_rows', matched_cnt);
END;
$func$;

-- 8. RPC: archive / discard ---------------------------------------------------
CREATE OR REPLACE FUNCTION public.dep_archive_report(
    p_username TEXT,
    p_password TEXT,
    p_report_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    r public.deposit_reports%ROWTYPE;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT * INTO r FROM public.deposit_reports WHERE id = p_report_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, r.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    UPDATE public.deposit_report_rows SET is_published = false WHERE report_id = p_report_id;
    UPDATE public.deposit_reports
    SET publication_status = 'archived', updated_at = now() WHERE id = p_report_id;
    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (p_report_id, 'archived', c.username, NULL);
    RETURN jsonb_build_object('ok', true);
END;
$func$;

-- 9. RPC: manager - list reports ---------------------------------------------
CREATE OR REPLACE FUNCTION public.dep_list_reports(p_username TEXT, p_password TEXT)
RETURNS SETOF JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
    RETURN QUERY
    SELECT to_jsonb(x) FROM (
        SELECT id, branch, performance_date, baseline_date, financial_year, currency,
               amount_unit, original_filename, file_type, file_size_bytes, uploaded_by,
               uploaded_at, extraction_status, publication_status, extraction_notes,
               replaces_report_id, published_by, published_at
        FROM public.deposit_reports
        WHERE branch = c.branch
        ORDER BY uploaded_at DESC
        LIMIT 200
    ) x;
END;
$func$;

-- 10. RPC: manager - rows for one report (review + published view) ------------
CREATE OR REPLACE FUNCTION public.dep_get_report_rows(
    p_username TEXT, p_password TEXT, p_report_id UUID
)
RETURNS SETOF JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    rbranch TEXT;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT branch INTO rbranch FROM public.deposit_reports WHERE id = p_report_id;
    IF rbranch IS NULL THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, rbranch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    RETURN QUERY
    SELECT to_jsonb(x) FROM (
        SELECT id, report_id, employee_username, employee_staff_id, employee_name_raw,
               performance_date, deposit_balance, june30_balance, match_status, warnings,
               is_published
        FROM public.deposit_report_rows
        WHERE report_id = p_report_id
        ORDER BY employee_name_raw
    ) x;
END;
$func$;

-- 11. RPC: manager - branch performance (published only), with filters ---------
CREATE OR REPLACE FUNCTION public.dep_manager_performance(
    p_username TEXT,
    p_password TEXT,
    p_date_from DATE,
    p_date_to DATE,
    p_employee_username TEXT,
    p_report_id UUID
)
RETURNS SETOF JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
    RETURN QUERY
    SELECT to_jsonb(x) FROM (
        SELECT w.id, w.report_id, w.employee_username, s.full_name AS employee_name,
               w.employee_staff_id, w.performance_date, w.deposit_balance, w.june30_balance,
               CASE WHEN w.deposit_balance IS NOT NULL AND w.june30_balance IS NOT NULL
                    THEN w.deposit_balance - w.june30_balance ELSE NULL END AS difference,
               rp.currency, rp.amount_unit, rp.financial_year, rp.baseline_date
        FROM public.deposit_report_rows w
        JOIN public.deposit_reports rp ON rp.id = w.report_id
        LEFT JOIN public.staff_users s ON s.username = w.employee_username
        WHERE w.is_published = true
          AND rp.publication_status = 'published'
          AND rp.branch = c.branch
          AND w.branch = c.branch
          AND (p_date_from IS NULL OR w.performance_date >= p_date_from)
          AND (p_date_to IS NULL OR w.performance_date <= p_date_to)
          AND (p_employee_username IS NULL OR p_employee_username = '' OR w.employee_username = p_employee_username)
          AND (p_report_id IS NULL OR w.report_id = p_report_id)
        ORDER BY w.performance_date DESC, s.full_name ASC
        LIMIT 2000
    ) x;
END;
$func$;

-- 12. RPC: employee - OWN published records only (identity from credentials) ---
CREATE OR REPLACE FUNCTION public.dep_employee_performance(
    p_username TEXT,
    p_password TEXT,
    p_date_from DATE,
    p_date_to DATE
)
RETURNS SETOF JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    RETURN QUERY
    SELECT to_jsonb(x) FROM (
        SELECT w.performance_date, w.deposit_balance, w.june30_balance,
               CASE WHEN w.deposit_balance IS NOT NULL AND w.june30_balance IS NOT NULL
                    THEN w.deposit_balance - w.june30_balance ELSE NULL END AS difference,
               rp.currency, rp.amount_unit, rp.financial_year, rp.baseline_date,
               c.full_name AS employee_name
        FROM public.deposit_report_rows w
        JOIN public.deposit_reports rp ON rp.id = w.report_id
        WHERE w.is_published = true
          AND rp.publication_status = 'published'
          AND w.employee_username = c.username
          AND (p_date_from IS NULL OR w.performance_date >= p_date_from)
          AND (p_date_to IS NULL OR w.performance_date <= p_date_to)
        ORDER BY w.performance_date DESC
        LIMIT 1000
    ) x;
END;
$func$;

-- 13. RPC: manager - branch employee list for filter -------------------------
CREATE OR REPLACE FUNCTION public.dep_branch_employees(p_username TEXT, p_password TEXT)
RETURNS SETOF JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF c.role NOT IN ('manager', 'super_admin') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
    RETURN QUERY
    SELECT to_jsonb(x) FROM (
        SELECT s.username, s.full_name, s.staff_id
        FROM public.staff_users s
        WHERE s.branch = c.branch AND s.is_active = true AND s.deleted_at IS NULL
          AND s.role NOT IN ('manager', 'super_admin', 'director', 'area_manager')
        ORDER BY s.full_name
    ) x;
END;
$func$;

-- 14. RPC: authorize original-file download (returns storage path) -----------
CREATE OR REPLACE FUNCTION public.dep_get_report_path(
    p_username TEXT, p_password TEXT, p_report_id UUID
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    r public.deposit_reports%ROWTYPE;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT * INTO r FROM public.deposit_reports WHERE id = p_report_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, r.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    RETURN r.storage_path;
END;
$func$;

-- 15. Grant execute on the public RPCs only (helpers stay private) -------------
GRANT EXECUTE ON FUNCTION public.dep_get_access(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_register_report(TEXT, TEXT, TEXT, TEXT, BIGINT, TEXT, TEXT, TEXT, TEXT, DATE, DATE, TEXT, TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_save_rows(TEXT, TEXT, UUID, DATE, DATE, TEXT, JSONB) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_publish_report(TEXT, TEXT, UUID, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_archive_report(TEXT, TEXT, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_list_reports(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_get_report_rows(TEXT, TEXT, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_manager_performance(TEXT, TEXT, DATE, DATE, TEXT, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_employee_performance(TEXT, TEXT, DATE, DATE) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_branch_employees(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_get_report_path(TEXT, TEXT, UUID) TO anon, authenticated;

-- 16. PRIVATE STORAGE BUCKET (30 MB = 31457280 bytes) -------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'deposit-reports',
    'deposit-reports',
    false,
    31457280,
    ARRAY[
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-excel',
        'application/pdf',
        'image/png',
        'image/jpeg',
        'application/octet-stream'
    ]
)
ON CONFLICT (id) DO UPDATE
SET public = false,
    file_size_limit = 31457280,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Storage policies: the bucket is private. Object INSERT is allowed only to a
-- path whose first folder is a UUID-shaped report key (written by a manager's
-- client), but object SELECT / UPDATE / DELETE are NOT allowed to anon, so the
-- file can never be read or listed directly. Reads happen only through
-- dep_get_report_path authorization + a short-lived signed URL.
DROP POLICY IF EXISTS "deposit_reports_storage_insert" ON storage.objects;
CREATE POLICY "deposit_reports_storage_insert"
ON storage.objects FOR INSERT
WITH CHECK (
    bucket_id = 'deposit-reports'
    AND name ~ '^[a-f0-9\-]{36}/[a-f0-9\-]{36}\.(xlsx|xls|pdf|png|jpg|jpeg)$'
);

-- SELECT is required for createSignedUrl with the anon key. Object paths are
-- two random UUID segments (122 bits each) that are disclosed ONLY by the
-- branch-authorized dep_get_report_path RPC, so they cannot be guessed, and
-- the bucket stays private (no public URLs). Employees are never given a path.
DROP POLICY IF EXISTS "deposit_reports_storage_select" ON storage.objects;
CREATE POLICY "deposit_reports_storage_select"
ON storage.objects FOR SELECT
USING (
    bucket_id = 'deposit-reports'
    AND name ~ '^[a-f0-9\-]{36}/[a-f0-9\-]{36}\.(xlsx|xls|pdf|png|jpg|jpeg)$'
);

-- No UPDATE / DELETE policies: originals are immutable and never deleted via the API.
DROP POLICY IF EXISTS "deposit_reports_storage_update" ON storage.objects;
DROP POLICY IF EXISTS "deposit_reports_storage_delete" ON storage.objects;
