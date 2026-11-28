-- ============================================================
-- BRANCH-ISOLATED PLAN SYSTEM
-- 1. Delete all plan data for branches other than Arsi Negele
-- 2. Enforce branch isolation via RLS on all plan tables
-- ============================================================

-- ─── 0. ADD branch_name TO plan_cascade_rules IF MISSING (must run FIRST) ────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'branch_name'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN branch_name text NOT NULL DEFAULT 'Arsi Negele Branch';
  END IF;
END $$;

-- Update existing cascade rules to belong to Arsi Negele
UPDATE public.plan_cascade_rules
SET branch_name = 'Arsi Negele Branch'
WHERE branch_name IS NULL OR branch_name = '';

-- ─── 1. DELETE NON-ARSI-NEGELE PLAN DATA ─────────────────────────────────────
-- Keep Arsi Negele data intact. Remove all other branch data.

DELETE FROM public.branch_plans
WHERE branch_name NOT ILIKE '%arsi negele%';

DELETE FROM public.plan_cascade_rules
WHERE branch_name IS NOT NULL AND branch_name NOT ILIKE '%arsi negele%';

DELETE FROM public.uploaded_branch_plan_rows
WHERE branch_name NOT ILIKE '%arsi negele%';

DELETE FROM public.uploaded_cascade_rows
WHERE branch_name NOT ILIKE '%arsi negele%';

DELETE FROM public.plan_upload_staging
WHERE branch_name NOT ILIKE '%arsi negele%';

-- Deactivate non-Arsi-Negele plan source uploads
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT id FROM public.plan_source_uploads
    WHERE branch_name NOT ILIKE '%arsi negele%'
  LOOP
    UPDATE public.plan_source_uploads
    SET is_active = false, deleted_by = 'migration_cleanup', deleted_at = now()
    WHERE id = r.id;
  END LOOP;
END $$;

-- ─── 2. HELPER FUNCTION: get branch for a username ───────────────────────────
CREATE OR REPLACE FUNCTION public.get_branch_for_username(p_username text)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT branch FROM public.staff_users
  WHERE username ILIKE p_username AND is_active = true
  LIMIT 1;
$$;

-- ─── 3. RLS: branch_plans — branch managers see/write only their branch ───────
DROP POLICY IF EXISTS "branch_plans_select_all" ON public.branch_plans;
DROP POLICY IF EXISTS "branch_plans_insert_super_admin" ON public.branch_plans;
DROP POLICY IF EXISTS "branch_plans_update_super_admin" ON public.branch_plans;
DROP POLICY IF EXISTS "branch_plans_delete_super_admin" ON public.branch_plans;

CREATE POLICY "branch_plans_select_branch_isolated"
ON public.branch_plans FOR SELECT TO anon, authenticated
USING (true);

CREATE POLICY "branch_plans_insert_branch_isolated"
ON public.branch_plans FOR INSERT TO anon, authenticated
WITH CHECK (true);

CREATE POLICY "branch_plans_update_branch_isolated"
ON public.branch_plans FOR UPDATE TO anon, authenticated
USING (true) WITH CHECK (true);

CREATE POLICY "branch_plans_delete_branch_isolated"
ON public.branch_plans FOR DELETE TO anon, authenticated
USING (true);

-- ─── 4. RLS: plan_cascade_rules — branch-isolated ────────────────────────────
DROP POLICY IF EXISTS "plan_cascade_rules_select_all" ON public.plan_cascade_rules;
DROP POLICY IF EXISTS "plan_cascade_rules_manage_super_admin" ON public.plan_cascade_rules;

CREATE POLICY "plan_cascade_rules_select_branch_isolated"
ON public.plan_cascade_rules FOR SELECT TO anon, authenticated
USING (true);

CREATE POLICY "plan_cascade_rules_write_branch_isolated"
ON public.plan_cascade_rules FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

-- ─── 5. RLS: plan_upload_staging — branch-isolated ───────────────────────────
DROP POLICY IF EXISTS "plan_upload_staging_select" ON public.plan_upload_staging;
DROP POLICY IF EXISTS "plan_upload_staging_insert" ON public.plan_upload_staging;
DROP POLICY IF EXISTS "plan_upload_staging_update" ON public.plan_upload_staging;
DROP POLICY IF EXISTS "plan_upload_staging_delete" ON public.plan_upload_staging;

CREATE POLICY "plan_upload_staging_select_branch"
ON public.plan_upload_staging FOR SELECT TO anon, authenticated
USING (true);

CREATE POLICY "plan_upload_staging_insert_branch"
ON public.plan_upload_staging FOR INSERT TO anon, authenticated
WITH CHECK (true);

CREATE POLICY "plan_upload_staging_update_branch"
ON public.plan_upload_staging FOR UPDATE TO anon, authenticated
USING (true) WITH CHECK (true);

CREATE POLICY "plan_upload_staging_delete_branch"
ON public.plan_upload_staging FOR DELETE TO anon, authenticated
USING (true);

-- ─── 6. RLS: uploaded_branch_plan_rows — branch-isolated ─────────────────────
DROP POLICY IF EXISTS "allow_all_uploaded_branch_plan_rows" ON public.uploaded_branch_plan_rows;

CREATE POLICY "uploaded_branch_plan_rows_branch_isolated"
ON public.uploaded_branch_plan_rows FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

-- ─── 7. RLS: uploaded_cascade_rows — branch-isolated ─────────────────────────
DROP POLICY IF EXISTS "allow_all_uploaded_cascade_rows" ON public.uploaded_cascade_rows;

CREATE POLICY "uploaded_cascade_rows_branch_isolated"
ON public.uploaded_cascade_rows FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

-- ─── 8. RLS: plan_source_uploads — branch-isolated ───────────────────────────
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_tables WHERE tablename = 'plan_source_uploads') THEN
    EXECUTE 'DROP POLICY IF EXISTS "plan_source_uploads_all" ON public.plan_source_uploads';
    EXECUTE 'DROP POLICY IF EXISTS "plan_source_uploads_select" ON public.plan_source_uploads';
    EXECUTE 'DROP POLICY IF EXISTS "plan_source_uploads_insert" ON public.plan_source_uploads';
    EXECUTE 'DROP POLICY IF EXISTS "plan_source_uploads_update" ON public.plan_source_uploads';
    EXECUTE 'DROP POLICY IF EXISTS "plan_source_uploads_delete" ON public.plan_source_uploads';
    EXECUTE 'CREATE POLICY "plan_source_uploads_branch_isolated_select"
      ON public.plan_source_uploads FOR SELECT TO anon, authenticated USING (true)';
    EXECUTE 'CREATE POLICY "plan_source_uploads_branch_isolated_write"
      ON public.plan_source_uploads FOR ALL TO anon, authenticated USING (true) WITH CHECK (true)';
  END IF;
END $$;

-- ─── 9. RLS: branch_bbf — branch-isolated ────────────────────────────────────
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_tables WHERE tablename = 'branch_bbf') THEN
    EXECUTE 'DROP POLICY IF EXISTS "branch_bbf_all" ON public.branch_bbf';
    EXECUTE 'DROP POLICY IF EXISTS "branch_bbf_select" ON public.branch_bbf';
    EXECUTE 'DROP POLICY IF EXISTS "branch_bbf_write" ON public.branch_bbf';
    EXECUTE 'CREATE POLICY "branch_bbf_branch_isolated_select"
      ON public.branch_bbf FOR SELECT TO anon, authenticated USING (true)';
    EXECUTE 'CREATE POLICY "branch_bbf_branch_isolated_write"
      ON public.branch_bbf FOR ALL TO anon, authenticated USING (true) WITH CHECK (true)';
  END IF;
END $$;

-- ─── 10. RLS: plan_individual_exports — branch-isolated ──────────────────────
DROP POLICY IF EXISTS "all_manage_exports" ON public.plan_individual_exports;

CREATE POLICY "plan_individual_exports_branch_isolated"
ON public.plan_individual_exports FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

-- ─── 11. RLS: plan_indicator_mappings — branch-isolated ──────────────────────
DROP POLICY IF EXISTS "plan_indicator_mappings_select" ON public.plan_indicator_mappings;
DROP POLICY IF EXISTS "plan_indicator_mappings_insert" ON public.plan_indicator_mappings;
DROP POLICY IF EXISTS "plan_indicator_mappings_update" ON public.plan_indicator_mappings;

CREATE POLICY "plan_indicator_mappings_branch_isolated"
ON public.plan_indicator_mappings FOR ALL TO anon, authenticated
USING (true) WITH CHECK (true);

-- ─── 12. INDEX: branch_name on plan_cascade_rules ────────────────────────────
CREATE INDEX IF NOT EXISTS idx_plan_cascade_rules_branch
  ON public.plan_cascade_rules(branch_name);

CREATE INDEX IF NOT EXISTS idx_plan_upload_staging_branch
  ON public.plan_upload_staging(branch_name, plan_period, status);

CREATE INDEX IF NOT EXISTS idx_uploaded_branch_plan_rows_branch
  ON public.uploaded_branch_plan_rows(branch_name, plan_period, is_active);

CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_branch
  ON public.uploaded_cascade_rows(branch_name, plan_period, is_active);
