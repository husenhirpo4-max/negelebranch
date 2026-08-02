-- ============================================================
-- StaffTrack Final Spec Migration
-- Arsi Negele Branch - Report, Security & Data Integrity
-- ============================================================

-- 1. Ensure audit_log table exists with all required columns (spec §11)
CREATE TABLE IF NOT EXISTS public.audit_log (
    id TEXT PRIMARY KEY DEFAULT (gen_random_uuid())::text,
    action TEXT NOT NULL,
    table_name TEXT NOT NULL DEFAULT 'activity_logs',
    record_id TEXT NOT NULL,
    manager_username TEXT NOT NULL,
    manager_name TEXT NOT NULL DEFAULT '',
    original_values JSONB,
    new_values JSONB,
    reason TEXT DEFAULT '',
    performed_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_audit_log_record_id ON public.audit_log(record_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_manager ON public.audit_log(manager_username);
CREATE INDEX IF NOT EXISTS idx_audit_log_performed_at ON public.audit_log(performed_at DESC);

ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "audit_log_manager_read" ON public.audit_log;
CREATE POLICY "audit_log_manager_read"
ON public.audit_log FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS "audit_log_insert" ON public.audit_log;
CREATE POLICY "audit_log_insert"
ON public.audit_log FOR INSERT TO public WITH CHECK (true);

-- 2. Case-insensitive username index on staff_users (spec §13)
CREATE INDEX IF NOT EXISTS idx_staff_users_username_lower
ON public.staff_users(LOWER(username));

-- 3. Ensure GIRDEG username is uppercase for consistent lookup (spec §5)
UPDATE public.staff_users
SET username = 'GIRDEG'
WHERE LOWER(username) = 'girdeg' AND username != 'GIRDEG';

-- 4. Ensure activity_logs has all required KPI columns (spec §1)
ALTER TABLE public.activity_logs
    ADD COLUMN IF NOT EXISTS incremental_deposit NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS incremental_ifb_deposit NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS cash_collection NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS customer_base NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS a_birr_pro_activation NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS atm_card_activation NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS biller_activation NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS biller_recruitment NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS agent_activation NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS pos_activation NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS daily_incremental NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS signature_captured NUMERIC DEFAULT 0,
    ADD COLUMN IF NOT EXISTS e_school NUMERIC DEFAULT 0;

-- 5. Index on activity_logs.date for fast date-filtered report queries (spec §1)
CREATE INDEX IF NOT EXISTS idx_activity_logs_date
ON public.activity_logs(date);

CREATE INDEX IF NOT EXISTS idx_activity_logs_username_lower
ON public.activity_logs(LOWER(username));

-- 6. Ensure RLS is enabled on activity_logs (spec §9, §12)
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;

-- Allow all reads (app enforces privacy in service layer)
DROP POLICY IF EXISTS "activity_logs_read" ON public.activity_logs;
CREATE POLICY "activity_logs_read"
ON public.activity_logs FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS "activity_logs_insert" ON public.activity_logs;
CREATE POLICY "activity_logs_insert"
ON public.activity_logs FOR INSERT TO public WITH CHECK (true);

DROP POLICY IF EXISTS "activity_logs_update" ON public.activity_logs;
CREATE POLICY "activity_logs_update"
ON public.activity_logs FOR UPDATE TO public USING (true);

DROP POLICY IF EXISTS "activity_logs_delete" ON public.activity_logs;
CREATE POLICY "activity_logs_delete"
ON public.activity_logs FOR DELETE TO public USING (true);

-- 7. Ensure RLS on activity_approvals
ALTER TABLE public.activity_approvals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "approvals_read" ON public.activity_approvals;
CREATE POLICY "approvals_read"
ON public.activity_approvals FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS "approvals_insert" ON public.activity_approvals;
CREATE POLICY "approvals_insert"
ON public.activity_approvals FOR INSERT TO public WITH CHECK (true);

DROP POLICY IF EXISTS "approvals_update" ON public.activity_approvals;
CREATE POLICY "approvals_update"
ON public.activity_approvals FOR UPDATE TO public USING (true);

DROP POLICY IF EXISTS "approvals_delete" ON public.activity_approvals;
CREATE POLICY "approvals_delete"
ON public.activity_approvals FOR DELETE TO public USING (true);
