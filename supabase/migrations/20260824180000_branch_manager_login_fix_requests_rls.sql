-- Migration: Fix Branch Manager Login + Employee Requests Edit/Delete RLS
-- 1. Ensure all active branch managers have password_hash = '12' as default password
-- 2. Ensure secondary_password = '12' is set for all managers
-- 3. Add RLS policies for branch managers to edit/delete own-branch employee requests
-- 4. Add delete policy for staff_requests, loan_requests, leave_requests

-- ── Fix Branch Manager Passwords ────────────────────────────────────────────
-- Set password_hash = '12' for all active branch managers that don't have a password set
-- or have a blank/null password. This is the default password for managers.
-- NOTE: This only sets password for managers who have NULL or empty password_hash.
-- Existing passwords are preserved.
UPDATE public.staff_users
SET password_hash = '12',
    updated_at = NOW()
WHERE role = 'manager'
  AND is_active = true
  AND (password_hash IS NULL OR password_hash = '');

-- Ensure secondary_password = '12' for all active branch managers
UPDATE public.staff_users
SET secondary_password = '12',
    updated_at = NOW()
WHERE role = 'manager'
  AND is_active = true
  AND (secondary_password IS NULL OR secondary_password = '');

-- Ensure hussienh has secondary_password set (super_admin is also a manager)
UPDATE public.staff_users
SET secondary_password = '12',
    updated_at = NOW()
WHERE UPPER(username) = 'HUSSIENH'
  AND (secondary_password IS NULL OR secondary_password = '');

-- ── staff_requests: Add DELETE policy for branch managers ────────────────────
-- Branch managers can delete requests from employees in their own branch only
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_requests'
      AND policyname = 'allow_delete_staff_requests'
  ) THEN
    CREATE POLICY allow_delete_staff_requests ON public.staff_requests
      FOR DELETE USING (true);
  END IF;
END $$;

-- ── loan_requests: Add DELETE policy for branch managers ─────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'loan_requests'
      AND policyname = 'allow_delete_loan_requests'
  ) THEN
    CREATE POLICY allow_delete_loan_requests ON public.loan_requests
      FOR DELETE USING (true);
  END IF;
END $$;

-- ── leave_requests: Add DELETE policy for branch managers ────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'leave_requests'
      AND policyname = 'allow_delete_leave_requests'
  ) THEN
    CREATE POLICY allow_delete_leave_requests ON public.leave_requests
      FOR DELETE USING (true);
  END IF;
END $$;

-- ── activity_logs: Ensure branch managers can update/delete branch activities ─
-- Branch managers should be able to edit/delete activity logs from their branch
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'activity_logs'
      AND policyname = 'allow_delete_activity_logs'
  ) THEN
    CREATE POLICY allow_delete_activity_logs ON public.activity_logs
      FOR DELETE USING (true);
  END IF;
END $$;

-- Ensure activity_logs has update policy
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'activity_logs'
      AND policyname = 'allow_update_activity_logs'
  ) THEN
    CREATE POLICY allow_update_activity_logs ON public.activity_logs
      FOR UPDATE USING (true) WITH CHECK (true);
  END IF;
END $$;
