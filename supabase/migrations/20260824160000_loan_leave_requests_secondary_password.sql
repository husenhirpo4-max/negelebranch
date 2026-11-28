-- Migration: Loan & Leave Requests + Secondary Password for Branch Managers
-- Adds loan_requests and leave_requests tables
-- Adds secondary_password column to staff_users for restricted sessions

-- ── Secondary password for Branch Managers ──────────────────────────────────
ALTER TABLE public.staff_users
  ADD COLUMN IF NOT EXISTS secondary_password TEXT;

-- ── Loan Requests Table ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.loan_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  -- Requester info
  requester_username TEXT NOT NULL,
  requester_name TEXT NOT NULL,
  staff_id TEXT,
  branch TEXT NOT NULL,
  -- Loan details
  loan_type TEXT NOT NULL, -- 'Housing Loan', 'Car/Vehicle Loan', 'Emergency Staff Loan'
  loan_amount NUMERIC(15,2) NOT NULL,
  request_details TEXT,
  -- Emergency Staff Loan only
  guarantor TEXT,
  monthly_repayment_amount NUMERIC(15,2),
  -- File attachment
  file_path TEXT,
  file_name TEXT,
  file_size BIGINT,
  file_type TEXT,
  -- Routing
  routed_to_manager TEXT,
  -- Status & decision
  status TEXT NOT NULL DEFAULT 'Pending', -- 'Pending', 'Approved', 'Rejected'
  manager_decision_by TEXT,
  manager_decision_at TIMESTAMPTZ,
  rejection_reason TEXT,
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_loan_requests_branch ON public.loan_requests (branch);
CREATE INDEX IF NOT EXISTS idx_loan_requests_requester ON public.loan_requests (requester_username);
CREATE INDEX IF NOT EXISTS idx_loan_requests_status ON public.loan_requests (status);
CREATE INDEX IF NOT EXISTS idx_loan_requests_loan_type ON public.loan_requests (loan_type);
CREATE INDEX IF NOT EXISTS idx_loan_requests_created_at ON public.loan_requests (created_at);

-- ── Leave Requests Table ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.leave_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  -- Requester info
  requester_username TEXT NOT NULL,
  requester_name TEXT NOT NULL,
  staff_id TEXT,
  branch TEXT NOT NULL,
  -- Leave details
  from_date DATE NOT NULL,
  to_date DATE NOT NULL,
  total_leave_days INTEGER NOT NULL,
  request_details TEXT,
  -- File attachment
  file_path TEXT,
  file_name TEXT,
  file_size BIGINT,
  file_type TEXT,
  -- Routing
  routed_to_manager TEXT,
  -- Status & decision
  status TEXT NOT NULL DEFAULT 'Pending', -- 'Pending', 'Approved', 'Rejected'
  manager_decision_by TEXT,
  manager_decision_at TIMESTAMPTZ,
  rejection_reason TEXT,
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_leave_requests_branch ON public.leave_requests (branch);
CREATE INDEX IF NOT EXISTS idx_leave_requests_requester ON public.leave_requests (requester_username);
CREATE INDEX IF NOT EXISTS idx_leave_requests_status ON public.leave_requests (status);
CREATE INDEX IF NOT EXISTS idx_leave_requests_from_date ON public.leave_requests (from_date);
CREATE INDEX IF NOT EXISTS idx_leave_requests_created_at ON public.leave_requests (created_at);

-- ── RLS for loan_requests ────────────────────────────────────────────────────
ALTER TABLE public.loan_requests ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'loan_requests' AND policyname = 'allow_read_loan_requests') THEN
    CREATE POLICY allow_read_loan_requests ON public.loan_requests FOR SELECT USING (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'loan_requests' AND policyname = 'allow_insert_loan_requests') THEN
    CREATE POLICY allow_insert_loan_requests ON public.loan_requests FOR INSERT WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'loan_requests' AND policyname = 'allow_update_loan_requests') THEN
    CREATE POLICY allow_update_loan_requests ON public.loan_requests FOR UPDATE USING (true);
  END IF;
END $$;

-- ── RLS for leave_requests ───────────────────────────────────────────────────
ALTER TABLE public.leave_requests ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'leave_requests' AND policyname = 'allow_read_leave_requests') THEN
    CREATE POLICY allow_read_leave_requests ON public.leave_requests FOR SELECT USING (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'leave_requests' AND policyname = 'allow_insert_leave_requests') THEN
    CREATE POLICY allow_insert_leave_requests ON public.leave_requests FOR INSERT WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'leave_requests' AND policyname = 'allow_update_leave_requests') THEN
    CREATE POLICY allow_update_leave_requests ON public.leave_requests FOR UPDATE USING (true);
  END IF;
END $$;

-- ── Set secondary_password = '12' for all branch managers ───────────────────
UPDATE public.staff_users
SET secondary_password = '12'
WHERE role = 'manager' AND is_active = true;
