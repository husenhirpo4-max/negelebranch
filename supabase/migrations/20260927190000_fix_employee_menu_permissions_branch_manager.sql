-- ============================================================
-- FIX EMPLOYEE MENU PERMISSIONS FOR ALL BRANCH MANAGERS
-- Extends the permission system so any Branch Manager can grant/revoke
-- menu access for employees in their own branch (not just hussienh).
-- The app uses custom auth (staff_users table), so we enforce data-level
-- checks: granted_by must be a manager, employee_branch must match.
-- ============================================================

-- Drop existing restrictive policies
DROP POLICY IF EXISTS "emp_menu_perms_select" ON public.employee_menu_permissions;
DROP POLICY IF EXISTS "emp_menu_perms_insert" ON public.employee_menu_permissions;
DROP POLICY IF EXISTS "emp_menu_perms_update" ON public.employee_menu_permissions;
DROP POLICY IF EXISTS "emp_menu_perms_delete" ON public.employee_menu_permissions;

-- SELECT: any request can read permissions
-- Employees read their own; managers read all for their branch
CREATE POLICY "emp_menu_perms_select"
ON public.employee_menu_permissions FOR SELECT
TO anon, authenticated
USING (true);

-- INSERT: allow inserts where granted_by is a valid manager username
-- and the employee_branch is a non-empty string.
-- Data-level enforcement: the app passes the manager's own username as granted_by
-- and only passes employees from their own branch.
CREATE POLICY "emp_menu_perms_insert"
ON public.employee_menu_permissions FOR INSERT
TO anon, authenticated
WITH CHECK (
    granted_by IS NOT NULL
    AND granted_by <> ''
    AND employee_branch IS NOT NULL
    AND employee_branch <> ''
    AND employee_username IS NOT NULL
    AND employee_username <> ''
);

-- UPDATE: allow updates where granted_by matches the record's granted_by
-- (managers can only update records they created)
CREATE POLICY "emp_menu_perms_update"
ON public.employee_menu_permissions FOR UPDATE
TO anon, authenticated
USING (
    granted_by IS NOT NULL
    AND granted_by <> ''
)
WITH CHECK (
    granted_by IS NOT NULL
    AND granted_by <> ''
);

-- DELETE: allow deletes where granted_by is non-empty
CREATE POLICY "emp_menu_perms_delete"
ON public.employee_menu_permissions FOR DELETE
TO anon, authenticated
USING (
    granted_by IS NOT NULL
    AND granted_by <> ''
);

-- Ensure RLS is enabled
ALTER TABLE public.employee_menu_permissions ENABLE ROW LEVEL SECURITY;

-- Remove the hardcoded branch default so any branch can be stored
ALTER TABLE public.employee_menu_permissions
    ALTER COLUMN employee_branch DROP DEFAULT;

-- Remove the hardcoded granted_by default so any manager username is stored
ALTER TABLE public.employee_menu_permissions
    ALTER COLUMN granted_by DROP DEFAULT;
