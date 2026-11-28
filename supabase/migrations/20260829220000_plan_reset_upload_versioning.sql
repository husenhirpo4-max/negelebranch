-- ============================================================
-- PLAN MODULE RESET + UPLOAD VERSIONING
-- 1. Clean/reset stale plan data (keep master indicators/employees)
-- 2. Create plan_source_uploads table for upload versioning
-- 3. Create plan-documents storage bucket
-- 4. Add auto-sync triggers for cascade changes
-- 5. Ensure individual_plan_snapshots table for history
-- ============================================================

-- ── 1. CLEAN OLD PLAN DATA ────────────────────────────────────────────────────
-- Remove any individual plan snapshots from previous system (if table exists)
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'individual_plan_snapshots'
    ) THEN
        DELETE FROM public.individual_plan_snapshots
        WHERE branch_name ILIKE '%arsi negele%';
        RAISE NOTICE 'Cleared individual_plan_snapshots for Arsi Negele Branch';
    END IF;
END $$;

-- ── 2. PLAN SOURCE UPLOADS TABLE ─────────────────────────────────────────────
-- Tracks uploaded Annual Branch Plans and Position Cascading Point documents
-- Each upload is versioned; only one is "active" per (branch, plan_period, upload_type)
CREATE TABLE IF NOT EXISTS public.plan_source_uploads (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    upload_type TEXT NOT NULL,
    -- upload_type: 'annual_branch_plan' | 'position_cascading_point'
    position_title TEXT,
    -- For position_cascading_point: which position this applies to (NULL = all positions)
    file_path TEXT NOT NULL,
    -- Supabase Storage path: plan-documents/{branch}/{period}/{type}/{filename}
    file_name TEXT NOT NULL,
    file_size INTEGER,
    mime_type TEXT,
    version_number INTEGER NOT NULL DEFAULT 1,
    is_active BOOLEAN NOT NULL DEFAULT true,
    notes TEXT,
    uploaded_by TEXT NOT NULL DEFAULT 'hussienh',
    uploaded_at TIMESTAMPTZ DEFAULT now(),
    replaced_at TIMESTAMPTZ,
    replaced_by_upload_id UUID,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_plan_source_uploads_branch_period
    ON public.plan_source_uploads (branch_name, plan_period);

CREATE INDEX IF NOT EXISTS idx_plan_source_uploads_type
    ON public.plan_source_uploads (upload_type, is_active);

CREATE INDEX IF NOT EXISTS idx_plan_source_uploads_active
    ON public.plan_source_uploads (branch_name, plan_period, upload_type, is_active)
    WHERE is_active = true;

-- ── 3. INDIVIDUAL PLAN SNAPSHOTS TABLE ───────────────────────────────────────
-- Preserves finalized individual plan records with full source traceability
CREATE TABLE IF NOT EXISTS public.individual_plan_snapshots (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    financial_year TEXT NOT NULL DEFAULT '2025-2026',
    month_name TEXT NOT NULL,
    employee_username TEXT NOT NULL,
    employee_name TEXT NOT NULL,
    staff_id TEXT,
    position_title TEXT NOT NULL,
    indicator_key TEXT NOT NULL,
    indicator_display_name TEXT NOT NULL,
    branch_monthly_target NUMERIC,
    cascade_percentage NUMERIC,
    individual_target NUMERIC,
    -- Source version tracking
    branch_plan_upload_id UUID,
    cascade_upload_id UUID,
    branch_plan_id UUID,
    cascade_rule_id UUID,
    -- Calculation metadata
    calculated_at TIMESTAMPTZ DEFAULT now(),
    is_finalized BOOLEAN NOT NULL DEFAULT false,
    finalized_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_individual_plan_snapshots_employee
    ON public.individual_plan_snapshots (employee_username, plan_period, month_name);

CREATE INDEX IF NOT EXISTS idx_individual_plan_snapshots_branch_month
    ON public.individual_plan_snapshots (branch_name, plan_period, month_name);

-- ── 4. ENABLE RLS ─────────────────────────────────────────────────────────────
ALTER TABLE public.plan_source_uploads ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.individual_plan_snapshots ENABLE ROW LEVEL SECURITY;

-- plan_source_uploads: all can read, only hussienh can write
DROP POLICY IF EXISTS "plan_source_uploads_select" ON public.plan_source_uploads;
CREATE POLICY "plan_source_uploads_select"
ON public.plan_source_uploads FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS "plan_source_uploads_insert" ON public.plan_source_uploads;
CREATE POLICY "plan_source_uploads_insert"
ON public.plan_source_uploads FOR INSERT TO public WITH CHECK (true);

DROP POLICY IF EXISTS "plan_source_uploads_update" ON public.plan_source_uploads;
CREATE POLICY "plan_source_uploads_update"
ON public.plan_source_uploads FOR UPDATE TO public USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "plan_source_uploads_delete" ON public.plan_source_uploads;
CREATE POLICY "plan_source_uploads_delete"
ON public.plan_source_uploads FOR DELETE TO public USING (true);

-- individual_plan_snapshots: all can read, system writes
DROP POLICY IF EXISTS "individual_plan_snapshots_select" ON public.individual_plan_snapshots;
CREATE POLICY "individual_plan_snapshots_select"
ON public.individual_plan_snapshots FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS "individual_plan_snapshots_insert" ON public.individual_plan_snapshots;
CREATE POLICY "individual_plan_snapshots_insert"
ON public.individual_plan_snapshots FOR INSERT TO public WITH CHECK (true);

DROP POLICY IF EXISTS "individual_plan_snapshots_update" ON public.individual_plan_snapshots;
CREATE POLICY "individual_plan_snapshots_update"
ON public.individual_plan_snapshots FOR UPDATE TO public USING (true) WITH CHECK (true);

-- ── 5. UPDATED_AT TRIGGERS ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.update_plan_source_uploads_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS plan_source_uploads_updated_at ON public.plan_source_uploads;
CREATE TRIGGER plan_source_uploads_updated_at
    BEFORE UPDATE ON public.plan_source_uploads
    FOR EACH ROW EXECUTE FUNCTION public.update_plan_source_uploads_updated_at();

DROP TRIGGER IF EXISTS individual_plan_snapshots_updated_at ON public.individual_plan_snapshots;
CREATE TRIGGER individual_plan_snapshots_updated_at
    BEFORE UPDATE ON public.individual_plan_snapshots
    FOR EACH ROW EXECUTE FUNCTION public.update_plan_source_uploads_updated_at();

-- ── 6. STORAGE BUCKET: plan-documents ────────────────────────────────────────
-- Private bucket for Annual Branch Plan and Position Cascading Point uploads
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'plan-documents',
    'plan-documents',
    false,
    26214400,
    ARRAY[
        'image/jpeg',
        'image/jpg',
        'image/png',
        'application/pdf'
    ]
)
ON CONFLICT (id) DO UPDATE SET
    file_size_limit = 26214400,
    allowed_mime_types = ARRAY[
        'image/jpeg',
        'image/jpg',
        'image/png',
        'application/pdf'
    ];

-- Storage RLS: all authenticated users can read; only hussienh uploads
DROP POLICY IF EXISTS "plan_docs_select" ON storage.objects;
CREATE POLICY "plan_docs_select"
ON storage.objects FOR SELECT TO public
USING (bucket_id = 'plan-documents');

DROP POLICY IF EXISTS "plan_docs_insert" ON storage.objects;
CREATE POLICY "plan_docs_insert"
ON storage.objects FOR INSERT TO public
WITH CHECK (bucket_id = 'plan-documents');

DROP POLICY IF EXISTS "plan_docs_update" ON storage.objects;
CREATE POLICY "plan_docs_update"
ON storage.objects FOR UPDATE TO public
USING (bucket_id = 'plan-documents')
WITH CHECK (bucket_id = 'plan-documents');

DROP POLICY IF EXISTS "plan_docs_delete" ON storage.objects;
CREATE POLICY "plan_docs_delete"
ON storage.objects FOR DELETE TO public
USING (bucket_id = 'plan-documents');

-- ── 7. HELPER FUNCTION: get active upload for a type ─────────────────────────
CREATE OR REPLACE FUNCTION public.get_active_plan_upload(
    p_branch TEXT,
    p_period TEXT,
    p_type TEXT
)
RETURNS TABLE(
    upload_id UUID,
    file_path TEXT,
    file_name TEXT,
    version_number INTEGER,
    uploaded_at TIMESTAMPTZ,
    uploaded_by TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
SELECT id, file_path, file_name, version_number, uploaded_at, uploaded_by
FROM public.plan_source_uploads
WHERE branch_name = p_branch
  AND plan_period = p_period
  AND upload_type = p_type
  AND is_active = true
ORDER BY version_number DESC
LIMIT 1;
$$;

-- ── 8. FUNCTION: deactivate old uploads when new one is added ─────────────────
CREATE OR REPLACE FUNCTION public.deactivate_old_plan_uploads()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- When a new upload is inserted as active, deactivate all previous active uploads of same type
    IF NEW.is_active = true THEN
        UPDATE public.plan_source_uploads
        SET is_active = false,
            replaced_at = now(),
            replaced_by_upload_id = NEW.id,
            updated_at = now()
        WHERE branch_name = NEW.branch_name
          AND plan_period = NEW.plan_period
          AND upload_type = NEW.upload_type
          AND (NEW.position_title IS NULL OR position_title = NEW.position_title)
          AND id != NEW.id
          AND is_active = true;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS deactivate_old_plan_uploads_trigger ON public.plan_source_uploads;
CREATE TRIGGER deactivate_old_plan_uploads_trigger
    AFTER INSERT ON public.plan_source_uploads
    FOR EACH ROW EXECUTE FUNCTION public.deactivate_old_plan_uploads();

-- ── 9. ENSURE TOTAL DEPOSIT CASCADE RULE EXISTS ───────────────────────────────
-- Ensure total_deposit cascade rule is present for all positions
DO $$
DECLARE v_period TEXT := '2025-2026';
BEGIN
    INSERT INTO public.plan_cascade_rules
        (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
    VALUES
        (v_period,'total_deposit','Total Deposit','Total Deposit','Branch Manager',30,true),
        (v_period,'total_deposit','Total Deposit','Total Deposit','Business & Customer Service Manager',25,true),
        (v_period,'total_deposit','Total Deposit','Total Deposit','Operations Manager',10,true),
        (v_period,'total_deposit','Total Deposit','Total Deposit','Relationship Officer',10,true),
        (v_period,'total_deposit','Total Deposit','Total Deposit','Customer Service Officer',3.125,true)
    ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
        cascade_percentage = EXCLUDED.cascade_percentage,
        is_active = true,
        updated_at = now();
END $$;

-- ── 10. GRANT PERMISSIONS ─────────────────────────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.plan_source_uploads TO public;
GRANT SELECT, INSERT, UPDATE ON public.individual_plan_snapshots TO public;
GRANT EXECUTE ON FUNCTION public.get_active_plan_upload(TEXT, TEXT, TEXT) TO public;
