-- Migration: Fix staff_requests table - ensure table exists and add response history columns
-- This migration is self-contained: creates the table if missing, then adds response columns

-- Step 1: Create the staff_requests table if it doesn't already exist
CREATE TABLE IF NOT EXISTS public.staff_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  requester_username TEXT NOT NULL,
  requester_name TEXT NOT NULL,
  requester_role TEXT NOT NULL,
  branch TEXT NOT NULL,
  request_category TEXT NOT NULL,
  request_details TEXT NOT NULL,
  routed_to_manager TEXT,
  routed_to_area_manager TEXT DEFAULT 'habamb',
  status TEXT NOT NULL DEFAULT 'Submitted',
  manager_note TEXT,
  area_manager_note TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_staff_requests_branch
  ON public.staff_requests (branch);

CREATE INDEX IF NOT EXISTS idx_staff_requests_requester
  ON public.staff_requests (requester_username);

CREATE INDEX IF NOT EXISTS idx_staff_requests_status
  ON public.staff_requests (status);

CREATE INDEX IF NOT EXISTS idx_staff_requests_role
  ON public.staff_requests (requester_role);

-- Enable RLS
ALTER TABLE public.staff_requests ENABLE ROW LEVEL SECURITY;

-- Step 2: Add response history columns if they don't exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_requests' AND column_name = 'manager_response'
  ) THEN
    ALTER TABLE public.staff_requests ADD COLUMN manager_response TEXT;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_requests' AND column_name = 'manager_response_by'
  ) THEN
    ALTER TABLE public.staff_requests ADD COLUMN manager_response_by TEXT;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_requests' AND column_name = 'manager_response_at'
  ) THEN
    ALTER TABLE public.staff_requests ADD COLUMN manager_response_at TIMESTAMPTZ;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_requests' AND column_name = 'area_manager_response'
  ) THEN
    ALTER TABLE public.staff_requests ADD COLUMN area_manager_response TEXT;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_requests' AND column_name = 'area_manager_response_by'
  ) THEN
    ALTER TABLE public.staff_requests ADD COLUMN area_manager_response_by TEXT;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_requests' AND column_name = 'area_manager_response_at'
  ) THEN
    ALTER TABLE public.staff_requests ADD COLUMN area_manager_response_at TIMESTAMPTZ;
  END IF;
END $$;

-- Step 3: Ensure RLS policies exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_requests' AND policyname = 'allow_read_staff_requests'
  ) THEN
    CREATE POLICY allow_read_staff_requests
      ON public.staff_requests
      FOR SELECT
      USING (true);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_requests' AND policyname = 'allow_insert_staff_requests'
  ) THEN
    CREATE POLICY allow_insert_staff_requests
      ON public.staff_requests
      FOR INSERT
      WITH CHECK (true);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_requests' AND policyname = 'allow_update_staff_requests'
  ) THEN
    CREATE POLICY allow_update_staff_requests
      ON public.staff_requests
      FOR UPDATE
      USING (true);
  END IF;
END $$;
