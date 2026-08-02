-- ============================================================
-- Enhancement Migration: Girdeg-only fields, Approval Workflow
-- Arsi Negele Branch - StaffTrack Enhancement
-- ============================================================

-- 1. Add ekub collection columns to activity_logs if not exists
ALTER TABLE public.activity_logs
    ADD COLUMN IF NOT EXISTS ekub_name TEXT DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS ekub_amount NUMERIC DEFAULT 0;

-- 2. Ensure activity_approvals has all required columns for BM workflow
ALTER TABLE public.activity_approvals
    ADD COLUMN IF NOT EXISTS username TEXT DEFAULT '';

-- 3. Backfill username from employee_id where username is empty
UPDATE public.activity_approvals
SET username = employee_id
WHERE (username IS NULL OR username = '') AND employee_id IS NOT NULL AND employee_id != '';

-- 4. Index for fast pending approvals lookup
CREATE INDEX IF NOT EXISTS idx_activity_approvals_status
ON public.activity_approvals(approval_status);

CREATE INDEX IF NOT EXISTS idx_activity_approvals_log_id
ON public.activity_approvals(activity_log_id);

-- 5. Ensure RLS policies on activity_approvals allow all operations
ALTER TABLE public.activity_approvals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "approvals_delete" ON public.activity_approvals;
CREATE POLICY "approvals_delete"
ON public.activity_approvals FOR DELETE TO public USING (true);
