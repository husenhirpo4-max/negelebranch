-- ============================================================
-- Special Director User: Read-Only Access to All Branches
-- Created by hussienh only via Branch Management screen
-- Director role: read-only access to all branches and reports
-- Director CANNOT: create, edit, delete, approve, amend, submit
-- ============================================================

-- Ensure director role users can SELECT from all key tables
-- but have NO INSERT/UPDATE/DELETE permissions

-- ── activity_logs: director can read all branches ────────────────────────
DO $$
BEGIN
  -- Drop existing director policy if any
  DROP POLICY IF EXISTS "director_read_all_activity_logs" ON public.activity_logs;
  
  CREATE POLICY "director_read_all_activity_logs"
    ON public.activity_logs
    FOR SELECT
    USING (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND su.role = 'director'
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── activity_approvals: director can read all branches ───────────────────
DO $$
BEGIN
  DROP POLICY IF EXISTS "director_read_all_activity_approvals" ON public.activity_approvals;
  
  CREATE POLICY "director_read_all_activity_approvals"
    ON public.activity_approvals
    FOR SELECT
    USING (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND su.role = 'director'
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── staff_users: director can read all (for employee lists) ─────────────
DO $$
BEGIN
  DROP POLICY IF EXISTS "director_read_all_staff_users" ON public.staff_users;
  
  CREATE POLICY "director_read_all_staff_users"
    ON public.staff_users
    FOR SELECT
    USING (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND su.role = 'director'
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── branches: director can read all ─────────────────────────────────────
DO $$
BEGIN
  DROP POLICY IF EXISTS "director_read_all_branches" ON public.branches;
  
  CREATE POLICY "director_read_all_branches"
    ON public.branches
    FOR SELECT
    USING (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND su.role = 'director'
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── audit_log: director can read all ────────────────────────────────────
DO $$
BEGIN
  DROP POLICY IF EXISTS "director_read_all_audit_log" ON public.audit_log;
  
  CREATE POLICY "director_read_all_audit_log"
    ON public.audit_log
    FOR SELECT
    USING (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND su.role = 'director'
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── Explicitly DENY write operations for director on activity_logs ───────
DO $$
BEGIN
  DROP POLICY IF EXISTS "director_no_insert_activity_logs" ON public.activity_logs;
  DROP POLICY IF EXISTS "director_no_update_activity_logs" ON public.activity_logs;
  DROP POLICY IF EXISTS "director_no_delete_activity_logs" ON public.activity_logs;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── Explicitly DENY write operations for director on activity_approvals ──
DO $$
BEGIN
  DROP POLICY IF EXISTS "director_no_insert_activity_approvals" ON public.activity_approvals;
  DROP POLICY IF EXISTS "director_no_update_activity_approvals" ON public.activity_approvals;
  DROP POLICY IF EXISTS "director_no_delete_activity_approvals" ON public.activity_approvals;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── Ensure hussienh (super_admin) can INSERT director users ──────────────
-- The staff_users INSERT policy should already allow super_admin.
-- This is a safety check — add policy if missing.
DO $$
BEGIN
  DROP POLICY IF EXISTS "super_admin_can_insert_director_users" ON public.staff_users;
  
  CREATE POLICY "super_admin_can_insert_director_users"
    ON public.staff_users
    FOR INSERT
    WITH CHECK (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND (su.role = 'super_admin' OR su.username = 'HUSSIENH')
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ── Ensure hussienh (super_admin) can UPDATE director users ─────────────
DO $$
BEGIN
  DROP POLICY IF EXISTS "super_admin_can_update_director_users" ON public.staff_users;
  
  CREATE POLICY "super_admin_can_update_director_users"
    ON public.staff_users
    FOR UPDATE
    USING (
      EXISTS (
        SELECT 1 FROM public.staff_users su
        WHERE su.username = current_setting('app.current_username', true)
          AND (su.role = 'super_admin' OR su.username = 'HUSSIENH')
          AND su.is_active = true
      )
    );
EXCEPTION WHEN OTHERS THEN NULL;
END $$;
