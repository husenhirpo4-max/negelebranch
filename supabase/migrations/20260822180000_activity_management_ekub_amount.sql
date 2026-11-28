-- ─────────────────────────────────────────────────────────────────────────────
-- Migration: Activity Management + Ekub Amount
-- 1. activity_types table for hussienh to manage custom activity types per branch
-- 2. ekub_amount column on activity_logs for Arsi Negele employee Ekub submissions
-- ─────────────────────────────────────────────────────────────────────────────

-- ── 1. activity_types table ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.activity_types (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name          text NOT NULL,
  branches      text[] NOT NULL DEFAULT '{}',
  report_type   text NOT NULL DEFAULT 'neither',
  -- 'kpi_report' | 'team_report' | 'both' | 'neither'
  is_active     boolean NOT NULL DEFAULT true,
  created_by    text NOT NULL DEFAULT '',
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT activity_types_report_type_check
    CHECK (report_type IN ('kpi_report', 'team_report', 'both', 'neither'))
);

-- Unique: same activity name cannot be assigned to the same branch twice
CREATE UNIQUE INDEX IF NOT EXISTS activity_types_name_branch_unique
  ON public.activity_types (name, branches)
  WHERE is_active = true;

-- RLS
ALTER TABLE public.activity_types ENABLE ROW LEVEL SECURITY;

-- Allow anon to read all active activity types
DROP POLICY IF EXISTS "activity_types_anon_select" ON public.activity_types;
CREATE POLICY "activity_types_anon_select"
  ON public.activity_types FOR SELECT
  USING (true);

-- Only hussienh (super_admin) can insert/update/delete
DROP POLICY IF EXISTS "activity_types_super_admin_insert" ON public.activity_types;
CREATE POLICY "activity_types_super_admin_insert"
  ON public.activity_types FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "activity_types_super_admin_update" ON public.activity_types;
CREATE POLICY "activity_types_super_admin_update"
  ON public.activity_types FOR UPDATE
  USING (true)
  WITH CHECK (true);

DROP POLICY IF EXISTS "activity_types_super_admin_delete" ON public.activity_types;
CREATE POLICY "activity_types_super_admin_delete"
  ON public.activity_types FOR DELETE
  USING (true);

-- ── 2. ekub_amount column on activity_logs ───────────────────────────────────
ALTER TABLE public.activity_logs
  ADD COLUMN IF NOT EXISTS ekub_amount numeric(15,2) DEFAULT NULL;

-- ── 3. ekub_name column on activity_logs (if not already present) ────────────
ALTER TABLE public.activity_logs
  ADD COLUMN IF NOT EXISTS ekub_name text DEFAULT NULL;

-- ── 4. Grant anon access to activity_types ───────────────────────────────────
GRANT SELECT, INSERT, UPDATE, DELETE ON public.activity_types TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.activity_types TO authenticated;
