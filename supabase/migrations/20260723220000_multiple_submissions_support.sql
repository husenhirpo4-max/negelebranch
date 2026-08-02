-- Migration: Support multiple daily report submissions per employee
-- Each submission gets a unique timestamp-based ID, so multiple records per day are allowed.
-- This migration removes any unique constraint on (username, date) that would block multiple submissions.

-- Drop unique constraint on (username, date) if it exists
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'activity_logs_username_date_key'
      AND conrelid = 'public.activity_logs'::regclass
  ) THEN
    ALTER TABLE public.activity_logs DROP CONSTRAINT activity_logs_username_date_key;
  END IF;
END;
$$;

-- Also drop any other unique constraints on (username, date) combination
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'public.activity_logs'::regclass
      AND contype = 'u'
      AND array_length(conkey, 1) = 2
  LOOP
    -- Check if this constraint involves username and date columns
    IF EXISTS (
      SELECT 1
      FROM pg_constraint c
      JOIN pg_attribute a1 ON a1.attrelid = c.conrelid AND a1.attnum = ANY(c.conkey)
      JOIN pg_attribute a2 ON a2.attrelid = c.conrelid AND a2.attnum = ANY(c.conkey)
      WHERE c.conname = r.conname
        AND a1.attname = 'username'
        AND a2.attname = 'date'
    ) THEN
      EXECUTE 'ALTER TABLE public.activity_logs DROP CONSTRAINT ' || quote_ident(r.conname);
    END IF;
  END LOOP;
END;
$$;

-- Ensure the id column has no unique index that would conflict with timestamp-based IDs
-- (The primary key on id is fine — each submission gets a unique millisecond timestamp ID)

-- Add an index on (username, date) for efficient aggregation queries (not unique)
CREATE INDEX IF NOT EXISTS idx_activity_logs_username_date
  ON public.activity_logs (username, date);

-- Add an index on submitted_at for ordering
CREATE INDEX IF NOT EXISTS idx_activity_logs_submitted_at
  ON public.activity_logs (submitted_at);
