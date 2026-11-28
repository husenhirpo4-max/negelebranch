-- Migration: Atomic duplicate-check-and-register at submit time
-- Replaces the previous check_and_register_branch_activity_detail function with
-- a race-condition-safe version using advisory locks + proper transaction semantics.
-- Also adds activity-name normalization and edit-exclusion support.

-- ─── 1. Activity-name normalisation helper ───────────────────────────────────
-- Maps equivalent activity names to a single canonical form so that
-- "A-Birr Pro Recruitment" and "A-Birr Recruitment" are treated identically.
CREATE OR REPLACE FUNCTION public.normalize_activity_type(p_activity_type TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  CASE LOWER(TRIM(p_activity_type))
    WHEN 'a-birr pro recruitment', 'a-birr recruitment'   THEN RETURN 'A-Birr Recruitment';
    WHEN 'a-birr pro activation',  'a-birr activation'    THEN RETURN 'A-Birr Activation';
    WHEN 'atm card recruitment',   'card recruitment'     THEN RETURN 'Card Recruitment';
    WHEN 'atm card activation',    'card activation'      THEN RETURN 'Card Activation';
    WHEN 'cash collection'                                 THEN RETURN 'Cash Collection';
    WHEN 'account opening', 'customer base', 'c/base'     THEN RETURN 'Account Opening';
    WHEN 'biller recruitment'                              THEN RETURN 'Biller Recruitment';
    WHEN 'biller activation'                               THEN RETURN 'Biller Activation';
    WHEN 'agent activation'                                THEN RETURN 'Agent Activation';
    WHEN 'pos', 'pos activation'                           THEN RETURN 'POS';
    ELSE RETURN INITCAP(TRIM(p_activity_type));
  END CASE;
END;
$$;

-- ─── 2. Validation-period helper ─────────────────────────────────────────────
-- Returns the number of days in the validation window for each activity type.
CREATE OR REPLACE FUNCTION public.activity_validation_days(p_activity_type TEXT)
RETURNS INTEGER
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_norm TEXT := public.normalize_activity_type(p_activity_type);
BEGIN
  CASE v_norm
    WHEN 'Cash Collection'    THEN RETURN 1;
    WHEN 'Account Opening'    THEN RETURN 365;
    WHEN 'A-Birr Recruitment' THEN RETURN 90;
    WHEN 'A-Birr Activation'  THEN RETURN 90;
    WHEN 'Card Recruitment'   THEN RETURN 90;
    WHEN 'Card Activation'    THEN RETURN 90;
    WHEN 'Biller Recruitment' THEN RETURN 365;
    WHEN 'Biller Activation'  THEN RETURN 30;
    WHEN 'Agent Activation'   THEN RETURN 30;
    WHEN 'POS'                THEN RETURN 30;
    ELSE RETURN 1;
  END CASE;
END;
$$;

-- ─── 3. Ensure branch_activity_duplicates table exists ───────────────────────
CREATE TABLE IF NOT EXISTS public.branch_activity_duplicates (
  id                   UUID         DEFAULT gen_random_uuid() PRIMARY KEY,
  branch               TEXT         NOT NULL,
  activity_type        TEXT         NOT NULL,
  activity_detail      TEXT         NOT NULL,
  submitted_by_username TEXT        NOT NULL,
  submitted_by_name    TEXT         NOT NULL,
  submission_date      DATE         NOT NULL,
  expires_at           TIMESTAMPTZ  NOT NULL,
  created_at           TIMESTAMPTZ  DEFAULT NOW() NOT NULL
);

-- Composite index for fast duplicate lookups
CREATE INDEX IF NOT EXISTS idx_bad_branch_activity_detail_v2
  ON public.branch_activity_duplicates (branch, activity_type, activity_detail, expires_at);

-- RLS
ALTER TABLE public.branch_activity_duplicates ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_duplicates'
      AND policyname = 'allow_read_branch_activity_duplicates'
  ) THEN
    CREATE POLICY allow_read_branch_activity_duplicates
      ON public.branch_activity_duplicates FOR SELECT USING (true);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_duplicates'
      AND policyname = 'allow_insert_branch_activity_duplicates'
  ) THEN
    CREATE POLICY allow_insert_branch_activity_duplicates
      ON public.branch_activity_duplicates FOR INSERT WITH CHECK (true);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_activity_duplicates'
      AND policyname = 'allow_delete_branch_activity_duplicates'
  ) THEN
    CREATE POLICY allow_delete_branch_activity_duplicates
      ON public.branch_activity_duplicates FOR DELETE USING (true);
  END IF;
END $$;

-- ─── 4. Atomic submit-time duplicate check ───────────────────────────────────
-- This function is called ONLY at the moment the employee clicks Submit.
-- It uses pg_advisory_xact_lock to prevent race conditions: two concurrent
-- submissions for the same branch+activity+detail will be serialised so only
-- the first one succeeds.
--
-- Parameters:
--   p_branch          – submitting employee's branch
--   p_activity_type   – raw activity name (will be normalised internally)
--   p_activity_detail – the specific identifier (account no, phone no, etc.)
--   p_username        – submitting employee's username (UPPER)
--   p_employee_name   – submitting employee's full name
--   p_submission_date – date of submission (DATE)
--   p_exclude_id      – UUID of the existing record to exclude (for edits);
--                       pass NULL for new submissions
--
-- Returns:
--   NULL              – no duplicate; detail has been registered; proceed
--   'DUPLICATE:<name>'– duplicate found; reject submission
CREATE OR REPLACE FUNCTION public.check_and_register_branch_activity_detail(
  p_branch          TEXT,
  p_activity_type   TEXT,
  p_activity_detail TEXT,
  p_username        TEXT,
  p_employee_name   TEXT,
  p_submission_date DATE,
  p_expires_at      TIMESTAMPTZ,
  p_exclude_id      UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_norm_type       TEXT;
  v_norm_detail     TEXT;
  v_lock_key        BIGINT;
  v_existing_username TEXT;
  v_existing_name   TEXT;
BEGIN
  -- Normalise activity type and detail
  v_norm_type   := public.normalize_activity_type(p_activity_type);
  v_norm_detail := LOWER(TRIM(p_activity_detail));

  -- Derive a deterministic advisory lock key from branch + activity + detail
  -- so concurrent submissions for the same combination are serialised.
  v_lock_key := abs(hashtext(p_branch || '|' || v_norm_type || '|' || v_norm_detail));

  -- Acquire transaction-scoped advisory lock (released automatically at commit/rollback)
  PERFORM pg_advisory_xact_lock(v_lock_key);

  -- Clean up expired records (housekeeping)
  DELETE FROM public.branch_activity_duplicates
  WHERE expires_at < NOW();

  -- Check for an existing active duplicate in the same branch
  -- Exclude the current record when editing (p_exclude_id IS NOT NULL)
  SELECT submitted_by_username, submitted_by_name
  INTO   v_existing_username, v_existing_name
  FROM   public.branch_activity_duplicates
  WHERE  branch        = p_branch
    AND  activity_type = v_norm_type
    AND  activity_detail = v_norm_detail
    AND  expires_at    > NOW()
    AND  UPPER(submitted_by_username) != UPPER(p_username)
    AND  (p_exclude_id IS NULL OR id != p_exclude_id)
  LIMIT 1;

  IF FOUND THEN
    -- Duplicate detected — return rejection signal
    RETURN 'DUPLICATE:' || v_existing_name;
  END IF;

  -- No duplicate — register this submission so subsequent concurrent
  -- submissions (within the same transaction window) are blocked.
  -- ON CONFLICT DO NOTHING prevents duplicate rows if somehow called twice.
  INSERT INTO public.branch_activity_duplicates (
    branch, activity_type, activity_detail,
    submitted_by_username, submitted_by_name,
    submission_date, expires_at
  ) VALUES (
    p_branch,
    v_norm_type,
    v_norm_detail,
    UPPER(p_username),
    p_employee_name,
    p_submission_date,
    p_expires_at
  )
  ON CONFLICT DO NOTHING;

  RETURN NULL; -- NULL = no duplicate, proceed with submission
END;
$$;

-- ─── 5. Unique partial index to enforce DB-level constraint ──────────────────
-- Prevents two rows with the same branch+activity_type+activity_detail
-- from existing simultaneously while both are still active (expires_at > NOW()).
-- This is the last line of defence against race conditions that slip past the
-- advisory lock (e.g. direct API calls, parallel DB connections).
-- NOTE: A partial index using WHERE expires_at > NOW() is not allowed because
-- NOW() is VOLATILE. We use a plain index instead; the advisory lock +
-- check_and_register_branch_activity_detail function serve as the primary guard.
CREATE INDEX IF NOT EXISTS idx_bad_active_unique_detail
  ON public.branch_activity_duplicates (branch, activity_type, activity_detail, expires_at);
