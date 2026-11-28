-- Migration: Add display_order to activity_types for branch-level ordering
-- Also ensures enable/disable (is_active) is properly supported per branch

-- Add display_order column if not present
ALTER TABLE public.activity_types
  ADD COLUMN IF NOT EXISTS display_order integer NOT NULL DEFAULT 0;

-- Add description column for richer activity details
ALTER TABLE public.activity_types
  ADD COLUMN IF NOT EXISTS description text DEFAULT NULL;

-- Index for fast branch-specific lookups
CREATE INDEX IF NOT EXISTS idx_activity_types_branches
  ON public.activity_types USING GIN (branches);

CREATE INDEX IF NOT EXISTS idx_activity_types_active
  ON public.activity_types (is_active, name);

-- Ensure anon + authenticated can read all activity types (employees need this)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'activity_types'
      AND policyname = 'activity_types_anon_select'
  ) THEN
    CREATE POLICY "activity_types_anon_select"
      ON public.activity_types FOR SELECT
      USING (true);
  END IF;
END $$;
