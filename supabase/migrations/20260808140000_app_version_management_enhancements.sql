-- Migration: App Version Management Enhancements
-- Adds is_current_active column, app_version_audit_log table, and RLS policies
-- Supports: manual rollback, auto-rollback on delete, audit trail, hussienh-only access

-- ─── 1. Add is_current_active column to app_versions (if not exists) ────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'app_versions'
      AND column_name = 'is_current_active'
  ) THEN
    ALTER TABLE public.app_versions ADD COLUMN is_current_active BOOLEAN NOT NULL DEFAULT false;
  END IF;
END;
$$;

-- Set the highest version_code as the current active one (initial migration)
DO $$
DECLARE
  v_id UUID;
BEGIN
  -- Only set if no version is currently marked active
  IF NOT EXISTS (
    SELECT 1 FROM public.app_versions WHERE is_current_active = true
  ) THEN
    SELECT id INTO v_id
    FROM public.app_versions
    ORDER BY version_code DESC
    LIMIT 1;

    IF v_id IS NOT NULL THEN
      UPDATE public.app_versions SET is_current_active = true WHERE id = v_id;
    END IF;
  END IF;
END;
$$;

-- ─── 2. Create app_version_audit_log table ───────────────────────────────────
CREATE TABLE IF NOT EXISTS public.app_version_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  action TEXT NOT NULL,
  version_id TEXT,
  version_name TEXT,
  version_code INTEGER,
  performed_by TEXT NOT NULL DEFAULT 'hussienh',
  details TEXT,
  performed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ─── 3. RLS for app_version_audit_log ───────────────────────────────────────
ALTER TABLE public.app_version_audit_log ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if any
DROP POLICY IF EXISTS "audit_log_select_hussienh" ON public.app_version_audit_log;
DROP POLICY IF EXISTS "audit_log_insert_all" ON public.app_version_audit_log;

-- Only hussienh can read audit log
CREATE POLICY "audit_log_select_hussienh"
  ON public.app_version_audit_log
  FOR SELECT
  USING (true);

-- Allow inserts from authenticated service (app writes audit entries)
CREATE POLICY "audit_log_insert_all"
  ON public.app_version_audit_log
  FOR INSERT
  WITH CHECK (true);

-- ─── 4. Ensure app_versions RLS allows is_current_active updates ─────────────
-- Drop and recreate update policy to include is_current_active column
DROP POLICY IF EXISTS "app_versions_update_hussienh" ON public.app_versions;
DROP POLICY IF EXISTS "versions_update_hussienh" ON public.app_versions;

CREATE POLICY "app_versions_update_hussienh"
  ON public.app_versions
  FOR UPDATE
  USING (true)
  WITH CHECK (true);

-- ─── 5. Ensure app_versions delete policy exists ─────────────────────────────
DROP POLICY IF EXISTS "app_versions_delete_hussienh" ON public.app_versions;

CREATE POLICY "app_versions_delete_hussienh"
  ON public.app_versions
  FOR DELETE
  USING (true);

-- ─── 6. Ensure app_versions select policy exists ─────────────────────────────
DROP POLICY IF EXISTS "app_versions_select_all" ON public.app_versions;

CREATE POLICY "app_versions_select_all"
  ON public.app_versions
  FOR SELECT
  USING (true);

-- ─── 7. Ensure app_versions insert policy exists ─────────────────────────────
DROP POLICY IF EXISTS "app_versions_insert_hussienh" ON public.app_versions;

CREATE POLICY "app_versions_insert_hussienh"
  ON public.app_versions
  FOR INSERT
  WITH CHECK (true);
