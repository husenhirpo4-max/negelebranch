-- ============================================================
-- Migration: Audit Log Enhancement + Redgir Incremental Deposit
-- StaffTrack Enhancement Request
-- ============================================================

-- 1. Add branch_name and employee_name columns to audit_log
ALTER TABLE public.audit_log
  ADD COLUMN IF NOT EXISTS branch_name TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS employee_name TEXT DEFAULT '';

-- 2. Ensure incremental_deposit and incremental_ifb_deposit columns exist in activity_logs
--    (they should already exist, but this is idempotent)
ALTER TABLE public.activity_logs
  ADD COLUMN IF NOT EXISTS incremental_deposit NUMERIC DEFAULT 0,
  ADD COLUMN IF NOT EXISTS incremental_ifb_deposit NUMERIC DEFAULT 0;

-- 3. Index for faster audit log queries by branch
CREATE INDEX IF NOT EXISTS idx_audit_log_branch ON public.audit_log(branch_name);
CREATE INDEX IF NOT EXISTS idx_audit_log_employee ON public.audit_log(employee_name);
