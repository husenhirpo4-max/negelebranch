-- Fix Employee Management RLS Policies
-- This app uses custom username/password auth (NOT Supabase Auth).
-- auth.uid() is always NULL for anon key requests.
-- All employee CRUD must go through SECURITY DEFINER functions OR open RLS policies.
-- We use open policies (TO anon, TO authenticated) so the anon key can call the DB functions
-- and also so direct table operations work correctly.

-- ─── 1. FIX RLS ON staff_users ───────────────────────────────────────────────

ALTER TABLE public.staff_users ENABLE ROW LEVEL SECURITY;

-- Drop all existing policies on staff_users
DROP POLICY IF EXISTS "staff_users_select" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_insert" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_update" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_delete" ON public.staff_users;
DROP POLICY IF EXISTS "Allow all operations on staff_users" ON public.staff_users;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.staff_users;
DROP POLICY IF EXISTS "Enable insert for authenticated users only" ON public.staff_users;
DROP POLICY IF EXISTS "Enable update for users based on email" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_open_access" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_anon_select" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_anon_insert" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_anon_update" ON public.staff_users;
DROP POLICY IF EXISTS "staff_users_anon_delete" ON public.staff_users;
DROP POLICY IF EXISTS "Allow anon full access" ON public.staff_users;
DROP POLICY IF EXISTS "allow_all_staff_users" ON public.staff_users;

-- Create open policies for anon role (custom auth app)
CREATE POLICY "staff_users_anon_select"
ON public.staff_users
FOR SELECT
TO anon
USING (true);

CREATE POLICY "staff_users_anon_insert"
ON public.staff_users
FOR INSERT
TO anon
WITH CHECK (true);

CREATE POLICY "staff_users_anon_update"
ON public.staff_users
FOR UPDATE
TO anon
USING (true)
WITH CHECK (true);

CREATE POLICY "staff_users_anon_delete"
ON public.staff_users
FOR DELETE
TO anon
USING (true);

-- Also allow authenticated role
CREATE POLICY "staff_users_auth_all"
ON public.staff_users
FOR ALL
TO authenticated
USING (true)
WITH CHECK (true);

-- ─── 2. FIX RLS ON employee_credentials ─────────────────────────────────────

ALTER TABLE public.employee_credentials ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "employee_credentials_select" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_insert" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_update" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_delete" ON public.employee_credentials;
DROP POLICY IF EXISTS "Allow all operations on employee_credentials" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_open_access" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_anon_select" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_anon_insert" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_anon_update" ON public.employee_credentials;
DROP POLICY IF EXISTS "employee_credentials_anon_delete" ON public.employee_credentials;
DROP POLICY IF EXISTS "allow_all_employee_credentials" ON public.employee_credentials;

CREATE POLICY "employee_credentials_anon_select"
ON public.employee_credentials
FOR SELECT
TO anon
USING (true);

CREATE POLICY "employee_credentials_anon_insert"
ON public.employee_credentials
FOR INSERT
TO anon
WITH CHECK (true);

CREATE POLICY "employee_credentials_anon_update"
ON public.employee_credentials
FOR UPDATE
TO anon
USING (true)
WITH CHECK (true);

CREATE POLICY "employee_credentials_anon_delete"
ON public.employee_credentials
FOR DELETE
TO anon
USING (true);

CREATE POLICY "employee_credentials_auth_all"
ON public.employee_credentials
FOR ALL
TO authenticated
USING (true)
WITH CHECK (true);

-- ─── 3. FIX RLS ON active_sessions ──────────────────────────────────────────

ALTER TABLE public.active_sessions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "active_sessions_anon_all" ON public.active_sessions;
DROP POLICY IF EXISTS "active_sessions_auth_all" ON public.active_sessions;
DROP POLICY IF EXISTS "Allow all operations on active_sessions" ON public.active_sessions;

CREATE POLICY "active_sessions_anon_all"
ON public.active_sessions
FOR ALL
TO anon
USING (true)
WITH CHECK (true);

CREATE POLICY "active_sessions_auth_all"
ON public.active_sessions
FOR ALL
TO authenticated
USING (true)
WITH CHECK (true);

-- ─── 4. RECREATE DB FUNCTIONS WITH CORRECT TEXT ID TYPE ──────────────────────
-- staff_users.id is TEXT (not UUID), so p_employee_id must be TEXT

-- Function: delete_employee_with_sync (TEXT id version)
CREATE OR REPLACE FUNCTION public.delete_employee_with_sync(
  p_employee_id TEXT,
  p_manager_branch TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_username TEXT;
  v_branch TEXT;
  v_count INT;
BEGIN
  -- Verify employee exists and belongs to manager's branch
  SELECT username, branch INTO v_username, v_branch
  FROM public.staff_users
  WHERE id = p_employee_id;

  IF v_username IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Employee not found');
  END IF;

  IF v_branch != p_manager_branch THEN
    RETURN jsonb_build_object('success', false, 'error', 'Access denied: employee belongs to a different branch');
  END IF;

  -- Soft-delete: deactivate the employee (preserves historical activity_logs)
  UPDATE public.staff_users
  SET
    is_active = false,
    deleted_at = NOW(),
    updated_at = NOW()
  WHERE id = p_employee_id;

  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count = 0 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Failed to delete employee — no rows updated');
  END IF;

  -- Update credentials table status
  UPDATE public.employee_credentials
  SET
    status = 'deleted',
    updated_at = NOW()
  WHERE UPPER(username) = UPPER(v_username);

  -- Invalidate any active sessions for this employee
  DELETE FROM public.active_sessions
  WHERE user_id = p_employee_id;

  RETURN jsonb_build_object('success', true, 'username', v_username);
EXCEPTION
  WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$func$;

-- Function: add_employee_with_sync
CREATE OR REPLACE FUNCTION public.add_employee_with_sync(
  p_username TEXT,
  p_full_name TEXT,
  p_team TEXT,
  p_role TEXT,
  p_branch TEXT,
  p_position TEXT,
  p_staff_id TEXT,
  p_password TEXT,
  p_created_by TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_existing_username TEXT;
  v_existing_staff_id TEXT;
  v_new_id TEXT;
BEGIN
  -- Check for duplicate username (case-insensitive)
  SELECT username INTO v_existing_username
  FROM public.staff_users
  WHERE UPPER(username) = UPPER(p_username)
  LIMIT 1;

  IF v_existing_username IS NOT NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Username already exists: ' || p_username);
  END IF;

  -- Check for duplicate staff_id within branch (if provided)
  IF p_staff_id IS NOT NULL AND p_staff_id != '' THEN
    SELECT staff_id INTO v_existing_staff_id
    FROM public.staff_users
    WHERE staff_id = p_staff_id
      AND branch = p_branch
      AND is_active = true
    LIMIT 1;

    IF v_existing_staff_id IS NOT NULL THEN
      RETURN jsonb_build_object('success', false, 'error', 'Staff ID already exists in this branch: ' || p_staff_id);
    END IF;
  END IF;

  -- Insert the new employee (id is TEXT with gen_random_uuid() default)
  INSERT INTO public.staff_users (
    username, full_name, team, role, branch, is_active,
    password_hash, position, staff_id, created_at, updated_at
  ) VALUES (
    p_username, p_full_name, p_team, p_role, p_branch, true,
    p_password, p_position, NULLIF(p_staff_id, ''), NOW(), NOW()
  )
  RETURNING id INTO v_new_id;

  -- Insert/update credentials
  INSERT INTO public.employee_credentials (
    username, plain_password, full_name, branch, team,
    position, role, staff_id, status, created_by, created_at, updated_at
  ) VALUES (
    p_username, p_password, p_full_name, p_branch, p_team,
    p_position, p_role, NULLIF(p_staff_id, ''), 'active', p_created_by, NOW(), NOW()
  )
  ON CONFLICT (username) DO UPDATE SET
    full_name = EXCLUDED.full_name,
    branch = EXCLUDED.branch,
    team = EXCLUDED.team,
    position = EXCLUDED.position,
    role = EXCLUDED.role,
    staff_id = EXCLUDED.staff_id,
    status = 'active',
    updated_at = NOW();

  RETURN jsonb_build_object('success', true, 'id', v_new_id, 'username', p_username);
EXCEPTION
  WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$func$;

-- Function: update_employee_with_team_sync (TEXT id version)
CREATE OR REPLACE FUNCTION public.update_employee_with_team_sync(
  p_employee_id TEXT,
  p_full_name TEXT,
  p_team TEXT,
  p_role TEXT,
  p_position TEXT,
  p_staff_id TEXT,
  p_manager_branch TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_username TEXT;
  v_branch TEXT;
  v_old_team TEXT;
  v_count INT;
BEGIN
  -- Verify employee exists and belongs to manager's branch
  SELECT username, branch, team INTO v_username, v_branch, v_old_team
  FROM public.staff_users
  WHERE id = p_employee_id;

  IF v_username IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Employee not found');
  END IF;

  IF v_branch != p_manager_branch THEN
    RETURN jsonb_build_object('success', false, 'error', 'Access denied: employee belongs to a different branch');
  END IF;

  -- Update employee
  UPDATE public.staff_users
  SET
    full_name = p_full_name,
    team = p_team,
    role = p_role,
    position = p_position,
    staff_id = NULLIF(p_staff_id, ''),
    updated_at = NOW()
  WHERE id = p_employee_id;

  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count = 0 THEN
    RETURN jsonb_build_object('success', false, 'error', 'Failed to update employee — no rows updated');
  END IF;

  -- Sync credentials table
  UPDATE public.employee_credentials
  SET
    full_name = p_full_name,
    team = p_team,
    role = p_role,
    position = p_position,
    staff_id = NULLIF(p_staff_id, ''),
    updated_at = NOW()
  WHERE UPPER(username) = UPPER(v_username);

  RETURN jsonb_build_object(
    'success', true,
    'username', v_username,
    'old_team', v_old_team,
    'new_team', p_team,
    'team_changed', (v_old_team IS DISTINCT FROM p_team)
  );
EXCEPTION
  WHEN OTHERS THEN
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$func$;

-- ─── 5. GRANT EXECUTE ON FUNCTIONS TO ANON ───────────────────────────────────

GRANT EXECUTE ON FUNCTION public.delete_employee_with_sync(TEXT, TEXT) TO anon;
GRANT EXECUTE ON FUNCTION public.add_employee_with_sync(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO anon;
GRANT EXECUTE ON FUNCTION public.update_employee_with_team_sync(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO anon;

-- Also grant to authenticated role
GRANT EXECUTE ON FUNCTION public.delete_employee_with_sync(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_employee_with_sync(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_employee_with_team_sync(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO authenticated;

-- ─── 6. ENSURE deleted_at AND staff_id COLUMNS EXIST ────────────────────────

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_users' AND column_name = 'deleted_at'
  ) THEN
    ALTER TABLE public.staff_users ADD COLUMN deleted_at TIMESTAMPTZ;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'staff_users' AND column_name = 'staff_id'
  ) THEN
    ALTER TABLE public.staff_users ADD COLUMN staff_id TEXT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'employee_credentials' AND column_name = 'staff_id'
  ) THEN
    ALTER TABLE public.employee_credentials ADD COLUMN staff_id TEXT;
  END IF;
END $$;
