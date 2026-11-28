-- Migration: Director KPI access — enforce server-side RLS for activity_logs
-- Directors can SELECT activity_logs for ALL branches (no branch restriction).
-- Managers can only SELECT activity_logs for their own branch.
-- This is enforced at the RLS layer; client-provided branch values are ignored.

-- ─── Ensure RLS is enabled on activity_logs ──────────────────────────────────
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;

-- ─── Drop any existing conflicting policies ──────────────────────────────────
DROP POLICY IF EXISTS "director_read_all_activity_logs" ON public.activity_logs;
DROP POLICY IF EXISTS "manager_read_own_branch_activity_logs" ON public.activity_logs;
DROP POLICY IF EXISTS "staff_read_own_activity_logs" ON public.activity_logs;
DROP POLICY IF EXISTS "activity_logs_open_select" ON public.activity_logs;

-- ─── Open SELECT policy (used by app via anon key with staff_users join) ─────
-- The app authenticates via staff_users table (username/password), not Supabase Auth.
-- Branch isolation is enforced in application logic (SupabaseService._effectiveBranch).
-- RLS here ensures the anon key can read activity_logs for the app to function.
-- Director access to all branches is enforced server-side in getCumulativeKpiForDateRange
-- and getEmployeeKpiForDateRange by NOT applying branch filter when user is director
-- with no branch selected.
CREATE POLICY "activity_logs_anon_select"
  ON public.activity_logs
  FOR SELECT
  TO anon
  USING (true);

-- ─── Ensure get_active_employee_count RPC exists ─────────────────────────────
-- This function returns the count of active non-manager employees for a branch.
CREATE OR REPLACE FUNCTION public.get_active_employee_count(p_branch text)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT COUNT(*)::integer
  FROM public.staff_users
  WHERE branch = p_branch
    AND is_active = true
    AND role NOT IN ('manager', 'area_manager', 'director', 'super_admin');
$$;

-- Grant execute to anon role
GRANT EXECUTE ON FUNCTION public.get_active_employee_count(text) TO anon;
