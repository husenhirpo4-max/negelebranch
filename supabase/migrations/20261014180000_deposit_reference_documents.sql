-- ============================================================
-- DEPOSIT PERFORMANCE: REFERENCE DOCUMENT WORKFLOW
-- Upload -> save securely (Draft) -> confirm as Active reference.
-- No OCR / employee-row prerequisite. Only one ACTIVE reference per
-- branch + reporting scope; previous reference becomes REPLACED and
-- is preserved. All access remains through credential-checked RPCs.
-- ============================================================

-- 1. COLUMNS -----------------------------------------------------------------
ALTER TABLE public.deposit_reports
    ADD COLUMN IF NOT EXISTS reference_status TEXT NOT NULL DEFAULT 'draft',
    ADD COLUMN IF NOT EXISTS reference_scope TEXT NOT NULL DEFAULT 'default',
    ADD COLUMN IF NOT EXISTS confirmed_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS confirmed_by TEXT,
    ADD COLUMN IF NOT EXISTS structured_status TEXT NOT NULL DEFAULT 'not_available';

ALTER TABLE public.deposit_reports
    DROP CONSTRAINT IF EXISTS deposit_reports_reference_status_check;
ALTER TABLE public.deposit_reports
    ADD CONSTRAINT deposit_reports_reference_status_check
    CHECK (reference_status IN ('draft', 'active', 'replaced', 'archived'));

ALTER TABLE public.deposit_reports
    DROP CONSTRAINT IF EXISTS deposit_reports_structured_status_check;
ALTER TABLE public.deposit_reports
    ADD CONSTRAINT deposit_reports_structured_status_check
    CHECK (structured_status IN ('not_available', 'available'));

-- extraction_status no longer drives any workflow; allow a neutral value.
ALTER TABLE public.deposit_reports
    DROP CONSTRAINT IF EXISTS deposit_reports_extraction_status_check;
ALTER TABLE public.deposit_reports
    ADD CONSTRAINT deposit_reports_extraction_status_check
    CHECK (extraction_status IN ('pending_review', 'manual_entry_required', 'failed', 'not_required'));

-- 2. BACKFILL existing records from the previous workflow --------------------
UPDATE public.deposit_reports
SET reference_status = CASE publication_status
        WHEN 'published' THEN 'active'
        WHEN 'replaced' THEN 'replaced'
        WHEN 'archived' THEN 'archived'
        WHEN 'failed' THEN 'archived'
        ELSE 'draft' END,
    reference_scope = COALESCE(NULLIF(btrim(financial_year), ''), 'default'),
    confirmed_at = CASE WHEN publication_status = 'published' THEN COALESCE(published_at, now()) ELSE NULL END,
    confirmed_by = CASE WHEN publication_status = 'published' THEN published_by ELSE NULL END
WHERE reference_status = 'draft' AND publication_status <> 'pending_review';

-- Defensive: if the old data somehow has more than one active per branch+scope,
-- keep the newest and mark the rest as replaced (so the unique index can be built).
UPDATE public.deposit_reports d
SET reference_status = 'replaced'
WHERE d.reference_status = 'active'
  AND EXISTS (
      SELECT 1 FROM public.deposit_reports n
      WHERE n.branch = d.branch AND n.reference_scope = d.reference_scope
        AND n.reference_status = 'active'
        AND (n.uploaded_at > d.uploaded_at OR (n.uploaded_at = d.uploaded_at AND n.id > d.id))
  );

-- 3. ONE ACTIVE REFERENCE PER BRANCH + SCOPE ----------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS idx_dep_reports_one_active
    ON public.deposit_reports (branch, reference_scope)
    WHERE reference_status = 'active';

CREATE INDEX IF NOT EXISTS idx_dep_reports_reference
    ON public.deposit_reports (branch, reference_status, uploaded_at DESC);

-- Retries must not create duplicates: identical file in the same branch while it
-- is still a draft or the active reference is the same record.
DROP INDEX IF EXISTS public.idx_dep_reports_dedupe;
CREATE UNIQUE INDEX IF NOT EXISTS idx_dep_reports_dedupe_ref
    ON public.deposit_reports (branch, file_hash)
    WHERE file_hash IS NOT NULL AND reference_status IN ('draft', 'active');

-- 4. RPC: register an upload as a Draft (no extraction state needed) ----------
DROP FUNCTION IF EXISTS public.dep_register_report(
    TEXT, TEXT, TEXT, TEXT, BIGINT, TEXT, TEXT, TEXT, TEXT, DATE, DATE, TEXT, TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.dep_register_reference(
    p_username TEXT,
    p_password TEXT,
    p_filename TEXT,
    p_file_type TEXT,
    p_file_size BIGINT,
    p_file_hash TEXT,
    p_storage_path TEXT,
    p_performance_date DATE,
    p_financial_year TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    existing public.deposit_reports%ROWTYPE;
    new_id UUID;
    fy TEXT;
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

    fy := NULLIF(btrim(COALESCE(p_financial_year, '')), '');

    IF p_file_hash IS NOT NULL THEN
        SELECT * INTO existing FROM public.deposit_reports
        WHERE branch = c.branch AND file_hash = p_file_hash
          AND reference_status IN ('draft', 'active')
        LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object(
                'report_id', existing.id,
                'duplicate', true,
                'reference_status', existing.reference_status,
                'storage_path', existing.storage_path
            );
        END IF;
    END IF;

    INSERT INTO public.deposit_reports (
        branch, performance_date, financial_year, reference_scope,
        original_filename, storage_path, file_type, file_size_bytes, file_hash,
        uploaded_by, extraction_status, publication_status, reference_status,
        structured_status
    ) VALUES (
        c.branch, p_performance_date, fy, COALESCE(fy, 'default'),
        p_filename, p_storage_path, lower(p_file_type), p_file_size, p_file_hash,
        c.username, 'not_required', 'pending_review', 'draft', 'not_available'
    ) RETURNING id INTO new_id;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (new_id, 'uploaded', c.username, p_filename);

    RETURN jsonb_build_object(
        'report_id', new_id,
        'duplicate', false,
        'reference_status', 'draft',
        'storage_path', p_storage_path
    );
END;
$func$;

-- 5. RPC: confirm a saved document as the active reference ---------------------
CREATE OR REPLACE FUNCTION public.dep_set_active_reference(
    p_username TEXT,
    p_password TEXT,
    p_report_id UUID,
    p_performance_date DATE,
    p_financial_year TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    r public.deposit_reports%ROWTYPE;
    prev RECORD;
    fy TEXT;
    scope_v TEXT;
    replaced_id UUID := NULL;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    SELECT * INTO r FROM public.deposit_reports WHERE id = p_report_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'NOT_FOUND'; END IF;
    IF NOT public.dep_can_manage_branch(c.role, c.branch, r.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    IF r.reference_status = 'active' THEN
        RETURN jsonb_build_object('report_id', r.id, 'already_active', true, 'replaced_report_id', NULL);
    END IF;
    IF r.reference_status NOT IN ('draft') THEN
        RAISE EXCEPTION 'ALREADY_PROCESSED';
    END IF;

    fy := NULLIF(btrim(COALESCE(p_financial_year, r.financial_year, '')), '');
    scope_v := COALESCE(fy, 'default');

    -- Serialize competing activations for the same branch + scope.
    PERFORM pg_advisory_xact_lock(hashtext(r.branch || '|' || scope_v));

    SELECT id, original_filename INTO prev FROM public.deposit_reports
    WHERE branch = r.branch AND reference_scope = scope_v
      AND reference_status = 'active' AND id <> r.id
    LIMIT 1;
    IF FOUND THEN
        replaced_id := prev.id;
        UPDATE public.deposit_reports
        SET reference_status = 'replaced', publication_status = 'replaced', updated_at = now()
        WHERE id = prev.id;
        INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
        VALUES (prev.id, 'replaced', c.username, 'Replaced by ' || r.id::TEXT);
    END IF;

    UPDATE public.deposit_reports
    SET reference_status = 'active',
        publication_status = 'published',
        reference_scope = scope_v,
        financial_year = fy,
        performance_date = COALESCE(p_performance_date, performance_date),
        confirmed_at = now(),
        confirmed_by = c.username,
        published_by = c.username,
        published_at = now(),
        replaces_report_id = replaced_id,
        updated_at = now()
    WHERE id = r.id;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (r.id, 'activated', c.username,
            CASE WHEN replaced_id IS NULL THEN 'Set as active reference'
                 ELSE 'Set as active reference; replaced ' || replaced_id::TEXT END);

    RETURN jsonb_build_object(
        'report_id', r.id,
        'already_active', false,
        'replaced_report_id', replaced_id
    );
END;
$func$;

-- 6. RPC: archive (keeps file + metadata; never deletes) -----------------------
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
    SET reference_status = 'archived', publication_status = 'archived', updated_at = now()
    WHERE id = p_report_id;
    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (p_report_id, 'archived', c.username, NULL);
    RETURN jsonb_build_object('ok', true);
END;
$func$;

-- 7. RPC: list all reports for the manager's branch (history) ------------------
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
               replaces_report_id, published_by, published_at,
               reference_status, reference_scope, confirmed_at, confirmed_by,
               structured_status
        FROM public.deposit_reports
        WHERE branch = c.branch
        ORDER BY uploaded_at DESC
        LIMIT 200
    ) x;
END;
$func$;

-- 8. RPC: current active reference (manager: full metadata; employee: status only)
CREATE OR REPLACE FUNCTION public.dep_get_active_reference(
    p_username TEXT,
    p_password TEXT,
    p_scope TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    r public.deposit_reports%ROWTYPE;
    is_mgr BOOLEAN;
    sc TEXT;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    is_mgr := c.role IN ('manager', 'super_admin');
    sc := NULLIF(btrim(COALESCE(p_scope, '')), '');

    SELECT * INTO r FROM public.deposit_reports
    WHERE branch = c.branch AND reference_status = 'active'
      AND (sc IS NULL OR reference_scope = sc)
    ORDER BY confirmed_at DESC NULLS LAST, uploaded_at DESC
    LIMIT 1;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('exists', false, 'is_manager', is_mgr);
    END IF;

    IF NOT is_mgr THEN
        -- Employees get a non-sensitive status only: never the file name, path or uploader.
        RETURN jsonb_build_object(
            'exists', true,
            'is_manager', false,
            'performance_date', r.performance_date,
            'financial_year', r.financial_year,
            'confirmed_at', r.confirmed_at
        );
    END IF;

    RETURN jsonb_build_object(
        'exists', true,
        'is_manager', true,
        'id', r.id,
        'original_filename', r.original_filename,
        'file_type', r.file_type,
        'file_size_bytes', r.file_size_bytes,
        'uploaded_by', r.uploaded_by,
        'uploaded_at', r.uploaded_at,
        'performance_date', r.performance_date,
        'financial_year', r.financial_year,
        'reference_scope', r.reference_scope,
        'confirmed_at', r.confirmed_at,
        'confirmed_by', r.confirmed_by,
        'structured_status', r.structured_status,
        'structured_rows', (
            SELECT count(*) FROM public.deposit_report_rows w
            WHERE w.report_id = r.id AND w.is_published = true
        )
    );
END;
$func$;

-- 9. Grants --------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.dep_register_reference(TEXT, TEXT, TEXT, TEXT, BIGINT, TEXT, TEXT, DATE, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_set_active_reference(TEXT, TEXT, UUID, DATE, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_archive_report(TEXT, TEXT, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_list_reports(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.dep_get_active_reference(TEXT, TEXT, TEXT) TO anon, authenticated;
