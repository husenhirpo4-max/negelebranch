-- Migration: Branch-wide duplicate activity validation
-- Adds a unique constraint table to prevent same activity detail being submitted
-- by multiple employees in the same branch within the specified validation period.

-- Create the branch_activity_duplicates table for tracking unique activity details per branch
CREATE TABLE IF NOT EXISTS public.branch_activity_duplicates (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  branch TEXT NOT NULL,
  activity_type TEXT NOT NULL,
  activity_detail TEXT NOT NULL,
  submitted_by_username TEXT NOT NULL,
  submitted_by_name TEXT NOT NULL,
  submission_date DATE NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- Index for fast duplicate lookups
CREATE INDEX IF NOT EXISTS idx_bad_branch_activity_detail
  ON public.branch_activity_duplicates (branch, activity_type, activity_detail, expires_at);

-- RLS: enable row-level security
ALTER TABLE public.branch_activity_duplicates ENABLE ROW LEVEL SECURITY;

-- Policy: allow all authenticated reads (needed for duplicate check)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_duplicates' AND policyname = 'allow_read_branch_activity_duplicates'
  ) THEN
    CREATE POLICY allow_read_branch_activity_duplicates
      ON public.branch_activity_duplicates
      FOR SELECT
      USING (true);
  END IF;
END $$;

-- Policy: allow insert (employees submitting)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_duplicates' AND policyname = 'allow_insert_branch_activity_duplicates'
  ) THEN
    CREATE POLICY allow_insert_branch_activity_duplicates
      ON public.branch_activity_duplicates
      FOR INSERT
      WITH CHECK (true);
  END IF;
END $$;

-- Policy: allow delete (cleanup of expired records)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_duplicates' AND policyname = 'allow_delete_branch_activity_duplicates'
  ) THEN
    CREATE POLICY allow_delete_branch_activity_duplicates
      ON public.branch_activity_duplicates
      FOR DELETE
      USING (true);
  END IF;
END $$;

-- Function: check and register a branch-wide activity detail
-- Returns: NULL if OK to proceed, or an error message if duplicate found
CREATE OR REPLACE FUNCTION public.check_and_register_branch_activity_detail(
  p_branch TEXT,
  p_activity_type TEXT,
  p_activity_detail TEXT,
  p_username TEXT,
  p_employee_name TEXT,
  p_submission_date DATE,
  p_expires_at TIMESTAMPTZ
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_existing_username TEXT;
  v_existing_name TEXT;
BEGIN
  -- Clean up expired records first
  DELETE FROM public.branch_activity_duplicates
  WHERE expires_at < NOW();

  -- Check for existing duplicate within the same branch and validation period
  SELECT submitted_by_username, submitted_by_name
  INTO v_existing_username, v_existing_name
  FROM public.branch_activity_duplicates
  WHERE branch = p_branch
    AND activity_type = p_activity_type
    AND LOWER(TRIM(activity_detail)) = LOWER(TRIM(p_activity_detail))
    AND expires_at > NOW()
    AND submitted_by_username != UPPER(p_username)
  LIMIT 1;

  IF FOUND THEN
    RETURN 'DUPLICATE:' || v_existing_name;
  END IF;

  -- No duplicate found — register this submission
  INSERT INTO public.branch_activity_duplicates (
    branch, activity_type, activity_detail,
    submitted_by_username, submitted_by_name,
    submission_date, expires_at
  ) VALUES (
    p_branch, p_activity_type, LOWER(TRIM(p_activity_detail)),
    UPPER(p_username), p_employee_name,
    p_submission_date, p_expires_at
  )
  ON CONFLICT DO NOTHING;

  RETURN NULL; -- NULL = no duplicate, proceed
END;
$$;
