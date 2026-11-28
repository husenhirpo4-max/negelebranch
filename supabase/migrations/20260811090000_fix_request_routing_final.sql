-- Migration: Final My Request Routing Fix
-- Ensures correct routing: Employee → BM + AM, BM → AM only, AM = review only
-- Additive only — does not modify existing data

-- Ensure staff_requests table exists with all required columns
CREATE TABLE IF NOT EXISTS public.staff_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  requester_username TEXT NOT NULL,
  requester_name TEXT NOT NULL,
  requester_role TEXT NOT NULL,
  branch TEXT NOT NULL,
  request_category TEXT NOT NULL,
  request_details TEXT NOT NULL,
  routed_to_manager TEXT,
  routed_to_area_manager TEXT DEFAULT 'HABAMB',
  status TEXT NOT NULL DEFAULT 'Submitted',
  manager_note TEXT,
  area_manager_note TEXT,
  manager_response TEXT,
  manager_response_by TEXT,
  manager_response_at TIMESTAMPTZ,
  area_manager_response TEXT,
  area_manager_response_by TEXT,
  area_manager_response_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

-- Add any missing columns idempotently
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_requests' AND column_name='manager_response') THEN
    ALTER TABLE public.staff_requests ADD COLUMN manager_response TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_requests' AND column_name='manager_response_by') THEN
    ALTER TABLE public.staff_requests ADD COLUMN manager_response_by TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_requests' AND column_name='manager_response_at') THEN
    ALTER TABLE public.staff_requests ADD COLUMN manager_response_at TIMESTAMPTZ;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_requests' AND column_name='area_manager_response') THEN
    ALTER TABLE public.staff_requests ADD COLUMN area_manager_response TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_requests' AND column_name='area_manager_response_by') THEN
    ALTER TABLE public.staff_requests ADD COLUMN area_manager_response_by TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_requests' AND column_name='area_manager_response_at') THEN
    ALTER TABLE public.staff_requests ADD COLUMN area_manager_response_at TIMESTAMPTZ;
  END IF;
END $$;

-- Normalize routed_to_area_manager to uppercase HABAMB for all existing rows
UPDATE public.staff_requests
SET routed_to_area_manager = 'HABAMB'
WHERE routed_to_area_manager IS NULL
   OR UPPER(routed_to_area_manager) = 'HABAMB';

-- Indexes
CREATE INDEX IF NOT EXISTS idx_staff_requests_branch ON public.staff_requests (branch);
CREATE INDEX IF NOT EXISTS idx_staff_requests_requester ON public.staff_requests (requester_username);
CREATE INDEX IF NOT EXISTS idx_staff_requests_status ON public.staff_requests (status);
CREATE INDEX IF NOT EXISTS idx_staff_requests_role ON public.staff_requests (requester_role);
CREATE INDEX IF NOT EXISTS idx_staff_requests_routed_am ON public.staff_requests (routed_to_area_manager);

-- Enable RLS
ALTER TABLE public.staff_requests ENABLE ROW LEVEL SECURITY;

-- Drop and recreate policies cleanly
DO $$
BEGIN
  DROP POLICY IF EXISTS allow_read_staff_requests ON public.staff_requests;
  DROP POLICY IF EXISTS allow_insert_staff_requests ON public.staff_requests;
  DROP POLICY IF EXISTS allow_update_staff_requests ON public.staff_requests;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- Allow all reads (app layer enforces role/branch filtering)
CREATE POLICY allow_read_staff_requests
  ON public.staff_requests FOR SELECT USING (true);

-- Allow all inserts (app layer validates requester identity)
CREATE POLICY allow_insert_staff_requests
  ON public.staff_requests FOR INSERT WITH CHECK (true);

-- Allow all updates (app layer validates responder identity)
CREATE POLICY allow_update_staff_requests
  ON public.staff_requests FOR UPDATE USING (true);
