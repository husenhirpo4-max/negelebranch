-- Migration: My Request system
-- Adds staff_requests table for employee and branch manager requests

CREATE TABLE IF NOT EXISTS public.staff_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  -- Requester info
  requester_username TEXT NOT NULL,
  requester_name TEXT NOT NULL,
  requester_role TEXT NOT NULL, -- 'staff' or 'manager'
  branch TEXT NOT NULL,
  -- Request content
  request_category TEXT NOT NULL, -- 'Personal', 'Special Case', 'HR', 'Credit', 'Audit', 'Other Operational'
  request_details TEXT NOT NULL,
  -- Routing
  routed_to_manager TEXT, -- branch manager username (for employee requests)
  routed_to_area_manager TEXT DEFAULT 'habamb', -- area manager username
  -- Status tracking
  status TEXT NOT NULL DEFAULT 'Submitted', -- 'Submitted', 'Under Review', 'Forwarded', 'Resolved', 'Rejected'
  manager_note TEXT,
  area_manager_note TEXT,
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- Indexes for fast queries
CREATE INDEX IF NOT EXISTS idx_staff_requests_branch
  ON public.staff_requests (branch);

CREATE INDEX IF NOT EXISTS idx_staff_requests_requester
  ON public.staff_requests (requester_username);

CREATE INDEX IF NOT EXISTS idx_staff_requests_status
  ON public.staff_requests (status);

CREATE INDEX IF NOT EXISTS idx_staff_requests_role
  ON public.staff_requests (requester_role);

-- RLS
ALTER TABLE public.staff_requests ENABLE ROW LEVEL SECURITY;

-- Allow all reads (filtered in app layer by role/branch)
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

-- Allow insert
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

-- Allow update (for status changes by manager/area manager)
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
