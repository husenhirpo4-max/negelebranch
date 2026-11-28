-- Migration: Plan Upload Review/Save flow + Individual Plan export tracking
-- Adds: plan_upload_staging (pending review), plan_individual_exports, storage bucket policies

-- 1. Staging table for uploaded documents pending Save confirmation
CREATE TABLE IF NOT EXISTS public.plan_upload_staging (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_name     text NOT NULL,
  plan_period     text NOT NULL,
  upload_type     text NOT NULL, -- 'annual_branch_plan' | 'position_cascading_point'
  file_name       text NOT NULL,
  file_path       text NOT NULL,
  file_size       bigint,
  mime_type       text,
  uploaded_by     text NOT NULL DEFAULT 'hussienh',
  uploaded_at     timestamptz NOT NULL DEFAULT now(),
  status          text NOT NULL DEFAULT 'pending_review', -- 'pending_review' | 'saved' | 'discarded'
  saved_at        timestamptz,
  saved_by        text,
  notes           text
);

-- RLS for staging table
ALTER TABLE public.plan_upload_staging ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "hussienh_manage_staging" ON public.plan_upload_staging;
CREATE POLICY "hussienh_manage_staging" ON public.plan_upload_staging
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.username = current_setting('app.current_user', true)
        AND (su.username = 'hussienh' OR su.role = 'super_admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.username = current_setting('app.current_user', true)
        AND (su.username = 'hussienh' OR su.role = 'super_admin')
    )
  );

-- Allow all authenticated users to read staging (for Review tab visibility)
DROP POLICY IF EXISTS "all_read_staging" ON public.plan_upload_staging;
CREATE POLICY "all_read_staging" ON public.plan_upload_staging
  FOR SELECT
  USING (true);

-- 2. Individual plan export log (tracks generated exports per employee)
CREATE TABLE IF NOT EXISTS public.plan_individual_exports (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_username text NOT NULL,
  plan_period     text NOT NULL,
  month           text NOT NULL,
  export_type     text NOT NULL, -- 'png' | 'pdf' | 'xlsx' | 'screenshot'
  file_path       text,
  file_name       text,
  file_size       bigint,
  generated_by    text,
  generated_at    timestamptz NOT NULL DEFAULT now(),
  supabase_synced boolean DEFAULT false
);

ALTER TABLE public.plan_individual_exports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "all_manage_exports" ON public.plan_individual_exports;
CREATE POLICY "all_manage_exports" ON public.plan_individual_exports
  FOR ALL USING (true) WITH CHECK (true);

-- 3. Ensure plan_source_uploads has a delete_reason column for audit
ALTER TABLE public.plan_source_uploads
  ADD COLUMN IF NOT EXISTS deleted_by text,
  ADD COLUMN IF NOT EXISTS deleted_at timestamptz,
  ADD COLUMN IF NOT EXISTS delete_reason text;

-- 4. Index for fast staging lookups
CREATE INDEX IF NOT EXISTS idx_staging_branch_period_type
  ON public.plan_upload_staging(branch_name, plan_period, upload_type, status);

CREATE INDEX IF NOT EXISTS idx_individual_exports_emp
  ON public.plan_individual_exports(employee_username, plan_period, month);
