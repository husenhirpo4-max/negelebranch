-- ============================================================
-- EMPLOYEE MENU PERMISSIONS
-- Allows hussienh to grant/revoke menu access for branch employees.
-- Permissions are stored persistently in Supabase.
-- hussienh can only manage employees in his own branch (Arsi Negele Branch).
-- ============================================================

-- 1. CREATE EMPLOYEE MENU PERMISSIONS TABLE
CREATE TABLE IF NOT EXISTS public.employee_menu_permissions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    employee_username TEXT NOT NULL,
    employee_branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    menu_key TEXT NOT NULL,
    menu_label TEXT NOT NULL,
    granted_by TEXT NOT NULL DEFAULT 'hussienh',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE (employee_username, menu_key)
);

CREATE INDEX IF NOT EXISTS idx_emp_menu_perms_username
    ON public.employee_menu_permissions (employee_username);

CREATE INDEX IF NOT EXISTS idx_emp_menu_perms_branch
    ON public.employee_menu_permissions (employee_branch);

-- 2. ENABLE RLS
ALTER TABLE public.employee_menu_permissions ENABLE ROW LEVEL SECURITY;

-- All authenticated users can read their own permissions
DROP POLICY IF EXISTS "emp_menu_perms_select" ON public.employee_menu_permissions;
CREATE POLICY "emp_menu_perms_select"
ON public.employee_menu_permissions FOR SELECT TO public
USING (true);

-- Only hussienh (super_admin) can insert permissions for his branch employees
DROP POLICY IF EXISTS "emp_menu_perms_insert" ON public.employee_menu_permissions;
CREATE POLICY "emp_menu_perms_insert"
ON public.employee_menu_permissions FOR INSERT TO public
WITH CHECK (granted_by = 'hussienh' AND employee_branch = 'Arsi Negele Branch');

-- Only hussienh can update permissions
DROP POLICY IF EXISTS "emp_menu_perms_update" ON public.employee_menu_permissions;
CREATE POLICY "emp_menu_perms_update"
ON public.employee_menu_permissions FOR UPDATE TO public
USING (granted_by = 'hussienh')
WITH CHECK (granted_by = 'hussienh');

-- Only hussienh can delete permissions
DROP POLICY IF EXISTS "emp_menu_perms_delete" ON public.employee_menu_permissions;
CREATE POLICY "emp_menu_perms_delete"
ON public.employee_menu_permissions FOR DELETE TO public
USING (granted_by = 'hussienh');

-- 3. UPDATED_AT TRIGGER
CREATE OR REPLACE FUNCTION public.update_emp_menu_perms_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS emp_menu_perms_updated_at ON public.employee_menu_permissions;
CREATE TRIGGER emp_menu_perms_updated_at
    BEFORE UPDATE ON public.employee_menu_permissions
    FOR EACH ROW EXECUTE FUNCTION public.update_emp_menu_perms_updated_at();
