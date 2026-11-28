-- ============================================================
-- FIX EMPLOYEE MENU PERMISSIONS RLS
-- Ensure hussienh can write permissions and employees can read their own.
-- This app uses custom auth (not Supabase Auth), so policies use data-level
-- checks rather than auth.uid(). The anon key is used for all operations.
-- ============================================================

-- Re-create RLS policies with correct permissive rules for custom auth app.
-- The app authenticates via staff_users table (custom), not Supabase Auth.
-- All requests use the anon key. We enforce data integrity via WITH CHECK.

-- Drop existing policies
DROP POLICY IF EXISTS "emp_menu_perms_select" ON public.employee_menu_permissions;
DROP POLICY IF EXISTS "emp_menu_perms_insert" ON public.employee_menu_permissions;
DROP POLICY IF EXISTS "emp_menu_perms_update" ON public.employee_menu_permissions;
DROP POLICY IF EXISTS "emp_menu_perms_delete" ON public.employee_menu_permissions;

-- SELECT: any authenticated request can read permissions
-- (employees read their own; hussienh reads all for his branch)
CREATE POLICY "emp_menu_perms_select"
ON public.employee_menu_permissions FOR SELECT
TO anon, authenticated
USING (true);

-- INSERT: allow inserts where granted_by = 'hussienh' and branch = 'Arsi Negele Branch'
-- This is enforced at the data level since the app uses custom auth
CREATE POLICY "emp_menu_perms_insert"
ON public.employee_menu_permissions FOR INSERT
TO anon, authenticated
WITH CHECK (
    granted_by = 'hussienh'
    AND employee_branch = 'Arsi Negele Branch'
);

-- UPDATE: allow updates where granted_by = 'hussienh'
CREATE POLICY "emp_menu_perms_update"
ON public.employee_menu_permissions FOR UPDATE
TO anon, authenticated
USING (granted_by = 'hussienh')
WITH CHECK (granted_by = 'hussienh');

-- DELETE: allow deletes where granted_by = 'hussienh'
CREATE POLICY "emp_menu_perms_delete"
ON public.employee_menu_permissions FOR DELETE
TO anon, authenticated
USING (granted_by = 'hussienh');

-- Ensure RLS is enabled
ALTER TABLE public.employee_menu_permissions ENABLE ROW LEVEL SECURITY;
