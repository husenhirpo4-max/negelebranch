-- Employee Management Fixes Migration
-- Adds staff_id column, ensures proper deletion/deactivation, and team sync

-- 1. Add staff_id column to staff_users if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'staff_users'
      AND column_name = 'staff_id'
  ) THEN
    ALTER TABLE public.staff_users ADD COLUMN staff_id TEXT;
  END IF;
END $$;

-- 2. Add staff_id column to employee_credentials if it doesn't exist
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'employee_credentials'
      AND column_name = 'staff_id'
  ) THEN
    ALTER TABLE public.employee_credentials ADD COLUMN staff_id TEXT;
  END IF;
END $$;

-- 3. Add deleted_at column to staff_users for soft-delete tracking
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'staff_users'
      AND column_name = 'deleted_at'
  ) THEN
    ALTER TABLE public.staff_users ADD COLUMN deleted_at TIMESTAMPTZ;
  END IF;
END $$;

-- 4. Function: delete_employee_with_sync
-- Performs soft-delete: sets is_active=false, deleted_at=now()
-- Preserves historical activity_logs records
-- Updates employee_credentials status to 'deleted'
CREATE OR REPLACE FUNCTION public.delete_employee_with_sync(
  p_employee_id UUID,
  p_manager_branch TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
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
    RETURN jsonb_build_object('success', false, 'error', 'Failed to delete employee');
  END IF;

  -- Update credentials table status
  UPDATE public.employee_credentials
  SET
    status = 'deleted',
    updated_at = NOW()
  WHERE username = v_username;

  -- Invalidate any active sessions for this employee
  DELETE FROM public.active_sessions
  WHERE user_id = p_employee_id::TEXT;

  RETURN jsonb_build_object('success', true, 'username', v_username);
END;
$$;

-- 5. Function: add_employee_with_sync
-- Adds employee with staff_id uniqueness check within branch
-- Returns error if staff_id already exists in the branch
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
AS $$
DECLARE
  v_existing_username TEXT;
  v_existing_staff_id TEXT;
  v_new_id UUID;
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

  -- Insert the new employee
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
END;
$$;

-- 6. Function: update_employee_with_team_sync
-- Updates employee details; if team changes, the team report auto-reflects
-- because getTeamReportForDate queries staff_users dynamically
CREATE OR REPLACE FUNCTION public.update_employee_with_team_sync(
  p_employee_id UUID,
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
AS $$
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
    RETURN jsonb_build_object('success', false, 'error', 'Failed to update employee');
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
  WHERE username = v_username;

  RETURN jsonb_build_object(
    'success', true,
    'username', v_username,
    'old_team', v_old_team,
    'new_team', p_team,
    'team_changed', (v_old_team != p_team)
  );
END;
$$;

-- Grant execute permissions
GRANT EXECUTE ON FUNCTION public.delete_employee_with_sync(UUID, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.add_employee_with_sync(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_employee_with_team_sync(UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;
