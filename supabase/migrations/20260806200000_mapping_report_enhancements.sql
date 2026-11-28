-- Migration: Enhance mapping_requests table and add activity name standardization support
-- Timestamp: 20260806200000

-- Add updated_by column to mapping_requests if not exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
    AND table_name = 'mapping_requests'
    AND column_name = 'updated_by'
  ) THEN
    ALTER TABLE public.mapping_requests ADD COLUMN updated_by TEXT;
  END IF;
END $$;

-- Add updated_at column to mapping_requests if not exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
    AND table_name = 'mapping_requests'
    AND column_name = 'updated_at'
  ) THEN
    ALTER TABLE public.mapping_requests ADD COLUMN updated_at TIMESTAMPTZ DEFAULT NOW();
  END IF;
END $$;

-- Add team column to mapping_requests if not exists (for team filter)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
    AND table_name = 'mapping_requests'
    AND column_name = 'team'
  ) THEN
    ALTER TABLE public.mapping_requests ADD COLUMN team TEXT;
  END IF;
END $$;

-- Normalize existing mapping_requests activity_type to standardized names
UPDATE public.mapping_requests
SET activity_type = 'Card Activation'
WHERE LOWER(TRIM(activity_type)) IN ('atm card activation', 'atm/card activation');

UPDATE public.mapping_requests
SET activity_type = 'Card Recruitment'
WHERE LOWER(TRIM(activity_type)) IN ('atm card recruitment', 'atm/card recruitment');

UPDATE public.mapping_requests
SET activity_type = 'A-Birr Pro Activation'
WHERE LOWER(TRIM(activity_type)) IN (
  'awash birr pro activation', 'a-birr activation', 'a birr pro activation', 'a birr activation'
);

UPDATE public.mapping_requests
SET activity_type = 'A-Birr Pro Recruitment'
WHERE LOWER(TRIM(activity_type)) IN (
  'awash birr pro recruitment', 'a-birr recruitment', 'a birr pro recruitment', 'a birr recruitment'
);

-- Ensure audit_log table has the required columns for mapping report audit trail
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'audit_log'
  ) THEN
    CREATE TABLE public.audit_log (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      action TEXT NOT NULL,
      table_name TEXT,
      record_id TEXT,
      manager_username TEXT,
      manager_name TEXT,
      branch_name TEXT,
      employee_name TEXT,
      original_values JSONB,
      new_values JSONB,
      reason TEXT,
      performed_at TIMESTAMPTZ DEFAULT NOW(),
      created_at TIMESTAMPTZ DEFAULT NOW()
    );
  END IF;
END $$;

-- Enable RLS on audit_log if not already enabled
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

-- RLS policy: managers can insert audit logs
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'audit_log' AND policyname = 'audit_log_manager_insert'
  ) THEN
    CREATE POLICY audit_log_manager_insert ON public.audit_log
      FOR INSERT TO anon, authenticated
      WITH CHECK (true);
  END IF;
END $$;

-- RLS policy: managers can read audit logs
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'audit_log' AND policyname = 'audit_log_manager_select'
  ) THEN
    CREATE POLICY audit_log_manager_select ON public.audit_log
      FOR SELECT TO anon, authenticated
      USING (true);
  END IF;
END $$;
