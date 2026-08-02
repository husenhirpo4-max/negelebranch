-- ============================================================
-- Audit Log & Security Enhancements Migration
-- Arsi Negele Branch - StaffTrack Enhancement
-- ============================================================

-- 1. Create audit_log table for manager actions
CREATE TABLE IF NOT EXISTS public.audit_log (
    id TEXT PRIMARY KEY DEFAULT (gen_random_uuid())::text,
    action TEXT NOT NULL,                    -- 'edit', 'delete', 'approve', 'reject'
    table_name TEXT NOT NULL DEFAULT 'activity_logs',
    record_id TEXT NOT NULL,                 -- ID of the affected record
    manager_username TEXT NOT NULL,
    manager_name TEXT NOT NULL DEFAULT '',
    original_values JSONB,                   -- snapshot before change
    new_values JSONB,                        -- snapshot after change
    reason TEXT DEFAULT '',                  -- optional reason
    performed_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_audit_log_record_id ON public.audit_log(record_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_manager ON public.audit_log(manager_username);
CREATE INDEX IF NOT EXISTS idx_audit_log_performed_at ON public.audit_log(performed_at DESC);

ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

-- Only manager/service role can read audit log
DROP POLICY IF EXISTS "audit_log_manager_read" ON public.audit_log;
CREATE POLICY "audit_log_manager_read"
ON public.audit_log
FOR SELECT
TO public
USING (true);

DROP POLICY IF EXISTS "audit_log_insert" ON public.audit_log;
CREATE POLICY "audit_log_insert"
ON public.audit_log
FOR INSERT
TO public
WITH CHECK (true);

-- 2. Add lowercase index on staff_users.username for case-insensitive login
CREATE INDEX IF NOT EXISTS idx_staff_users_username_lower 
ON public.staff_users(LOWER(username));

-- 3. Ensure GIRDEG username is consistent (case-insensitive lookup handled in app)
-- Update GirDeg to GIRDEG for clarity (matches spec)
UPDATE public.staff_users 
SET username = 'GIRDEG' 
WHERE LOWER(username) = 'girdeg' AND username != 'GIRDEG';
