-- Migration: Create branch_activity_details table
-- The check_and_register_branch_activity_detail function (added in migration
-- 20260812600000) references this table but it was never created.
-- The original migration (20260811070000) created branch_activity_duplicates
-- under a different schema; this migration creates the correct table.

CREATE TABLE IF NOT EXISTS public.branch_activity_details (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  branch TEXT NOT NULL,
  activity_type TEXT NOT NULL,
  activity_detail TEXT NOT NULL,
  username TEXT NOT NULL,
  employee_name TEXT NOT NULL,
  submission_date DATE NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- Index for fast duplicate lookups (matches WHERE clause in the function)
CREATE INDEX IF NOT EXISTS idx_bad_branch_activity_details
  ON public.branch_activity_details (branch, activity_type, activity_detail, submission_date);

-- RLS: enable row-level security
ALTER TABLE public.branch_activity_details ENABLE ROW LEVEL SECURITY;

-- Policy: allow all authenticated reads (needed for duplicate check)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_details'
      AND policyname = 'allow_read_branch_activity_details'
  ) THEN
    CREATE POLICY allow_read_branch_activity_details
      ON public.branch_activity_details
      FOR SELECT
      USING (true);
  END IF;
END $$;

-- Policy: allow insert (employees submitting)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_details'
      AND policyname = 'allow_insert_branch_activity_details'
  ) THEN
    CREATE POLICY allow_insert_branch_activity_details
      ON public.branch_activity_details
      FOR INSERT
      WITH CHECK (true);
  END IF;
END $$;

-- Policy: allow delete (cleanup of expired records)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_details'
      AND policyname = 'allow_delete_branch_activity_details'
  ) THEN
    CREATE POLICY allow_delete_branch_activity_details
      ON public.branch_activity_details
      FOR DELETE
      USING (true);
  END IF;
END $$;

-- Grant access to authenticated users
GRANT SELECT, INSERT, DELETE ON public.branch_activity_details TO authenticated;
