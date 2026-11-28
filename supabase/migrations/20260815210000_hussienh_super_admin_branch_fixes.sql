-- ============================================================
-- Migration: hussienh super_admin + arsi_negele manager,
--            enhanced branch provisioning with manager/exception user accounts
-- ============================================================

-- 1. Ensure hussienh has super_admin role
UPDATE staff_users
SET role = 'super_admin'
WHERE UPPER(username) = 'HUSSIENH';

-- 2. Insert a secondary record for hussienh as Arsi Negele Branch Manager
--    (only if it doesn't already exist as a separate manager record)
--    We use a flag column approach: hussienh's primary record gets both roles
--    by setting role = 'super_admin' and branch = 'Arsi Negele Branch'
UPDATE staff_users
SET branch = 'Arsi Negele Branch'
WHERE UPPER(username) = 'HUSSIENH'
  AND (branch IS NULL OR branch = '' OR branch = 'Arsi Negele Branch');

-- 3. Drop and recreate provision_new_branch with full manager + exception user creation
DROP FUNCTION IF EXISTS provision_new_branch(TEXT, TEXT, TEXT, TEXT, TEXT);
DROP FUNCTION IF EXISTS provision_new_branch(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT);

CREATE OR REPLACE FUNCTION provision_new_branch(
  p_branch_name        TEXT,
  p_branch_code        TEXT,
  p_created_by         TEXT,
  p_exception_username TEXT DEFAULT NULL,
  p_exception_fullname TEXT DEFAULT NULL,
  -- Manager account params (optional)
  p_manager_fullname   TEXT DEFAULT NULL,
  p_manager_username   TEXT DEFAULT NULL,
  p_manager_password   TEXT DEFAULT NULL,
  -- Exception user account params (optional — creates a real staff account)
  p_exc_user_fullname  TEXT DEFAULT NULL,
  p_exc_user_username  TEXT DEFAULT NULL,
  p_exc_user_password  TEXT DEFAULT NULL,
  p_exc_user_team      TEXT DEFAULT 'Team A'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_branch_id     UUID;
  v_manager_id    TEXT;
  v_exc_user_id   TEXT;
  v_final_exc_username TEXT;
BEGIN
  -- Validate required params
  IF p_branch_name IS NULL OR TRIM(p_branch_name) = '' THEN
    RETURN jsonb_build_object('success', false, 'error', 'Branch name is required');
  END IF;
  IF p_branch_code IS NULL OR TRIM(p_branch_code) = '' THEN
    RETURN jsonb_build_object('success', false, 'error', 'Branch code is required');
  END IF;

  -- Check for duplicate branch name
  IF EXISTS (SELECT 1 FROM branches WHERE LOWER(branch_name) = LOWER(TRIM(p_branch_name))) THEN
    RETURN jsonb_build_object('success', false, 'error', 'A branch with this name already exists');
  END IF;

  -- Insert branch record
  INSERT INTO branches (branch_name, branch_code, is_active, created_by, created_at, updated_at)
  VALUES (
    TRIM(p_branch_name),
    UPPER(TRIM(p_branch_code)),
    true,
    p_created_by,
    NOW(),
    NOW()
  )
  RETURNING id INTO v_branch_id;

  -- Create Branch Manager account if provided
  IF p_manager_fullname IS NOT NULL AND TRIM(p_manager_fullname) != ''
     AND p_manager_username IS NOT NULL AND TRIM(p_manager_username) != ''
     AND p_manager_password IS NOT NULL AND TRIM(p_manager_password) != '' THEN

    -- Check username uniqueness
    IF EXISTS (SELECT 1 FROM staff_users WHERE UPPER(username) = UPPER(TRIM(p_manager_username))) THEN
      RETURN jsonb_build_object('success', false, 'error', 'Manager username already exists: ' || p_manager_username);
    END IF;

    v_manager_id := gen_random_uuid()::TEXT;
    INSERT INTO staff_users (id, username, full_name, team, role, branch, password_hash, is_active, created_at, updated_at)
    VALUES (
      v_manager_id,
      UPPER(TRIM(p_manager_username)),
      TRIM(p_manager_fullname),
      'Management',
      'manager',
      TRIM(p_branch_name),
      TRIM(p_manager_password),
      true,
      NOW(),
      NOW()
    );

    -- Create credentials record for manager
    INSERT INTO employee_credentials (username, full_name, branch, role, team, status, created_at, updated_at)
    VALUES (
      UPPER(TRIM(p_manager_username)),
      TRIM(p_manager_fullname),
      TRIM(p_branch_name),
      'manager',
      'Management',
      'active',
      NOW(),
      NOW()
    )
    ON CONFLICT (username) DO NOTHING;
  END IF;

  -- Create Exception User account if provided
  IF p_exc_user_fullname IS NOT NULL AND TRIM(p_exc_user_fullname) != ''
     AND p_exc_user_username IS NOT NULL AND TRIM(p_exc_user_username) != ''
     AND p_exc_user_password IS NOT NULL AND TRIM(p_exc_user_password) != '' THEN

    -- Check username uniqueness
    IF EXISTS (SELECT 1 FROM staff_users WHERE UPPER(username) = UPPER(TRIM(p_exc_user_username))) THEN
      RETURN jsonb_build_object('success', false, 'error', 'Exception user username already exists: ' || p_exc_user_username);
    END IF;

    v_exc_user_id := gen_random_uuid()::TEXT;
    INSERT INTO staff_users (id, username, full_name, team, role, branch, password_hash, is_active, created_at, updated_at)
    VALUES (
      v_exc_user_id,
      UPPER(TRIM(p_exc_user_username)),
      TRIM(p_exc_user_fullname),
      COALESCE(NULLIF(TRIM(p_exc_user_team), ''), 'Team A'),
      'staff',
      TRIM(p_branch_name),
      TRIM(p_exc_user_password),
      true,
      NOW(),
      NOW()
    );

    -- Create credentials record for exception user
    INSERT INTO employee_credentials (username, full_name, branch, role, team, status, created_at, updated_at)
    VALUES (
      UPPER(TRIM(p_exc_user_username)),
      TRIM(p_exc_user_fullname),
      TRIM(p_branch_name),
      'staff',
      COALESCE(NULLIF(TRIM(p_exc_user_team), ''), 'Team A'),
      'active',
      NOW(),
      NOW()
    )
    ON CONFLICT (username) DO NOTHING;

    v_final_exc_username := UPPER(TRIM(p_exc_user_username));
  ELSIF p_exception_username IS NOT NULL AND TRIM(p_exception_username) != '' THEN
    v_final_exc_username := UPPER(TRIM(p_exception_username));
  END IF;

  -- Set exception user for the branch if provided
  IF v_final_exc_username IS NOT NULL THEN
    INSERT INTO branch_exception_users (branch_name, exception_username, exception_full_name, set_by, created_at, updated_at)
    VALUES (
      TRIM(p_branch_name),
      v_final_exc_username,
      COALESCE(p_exc_user_fullname, p_exception_fullname, v_final_exc_username),
      p_created_by,
      NOW(),
      NOW()
    )
    ON CONFLICT (branch_name) DO UPDATE
      SET exception_username = EXCLUDED.exception_username,
          exception_full_name = EXCLUDED.exception_full_name,
          set_by = EXCLUDED.set_by,
          updated_at = NOW();
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'branch_id', v_branch_id::TEXT,
    'branch_name', TRIM(p_branch_name),
    'branch_code', UPPER(TRIM(p_branch_code)),
    'manager_username', COALESCE(UPPER(TRIM(p_manager_username)), NULL),
    'exception_username', v_final_exc_username
  );

EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION provision_new_branch(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) TO anon, authenticated;

-- 4. Ensure super_admin is treated as manager in RLS (open policies already exist)
-- Make sure hussienh can access all branches' employees
-- The existing open RLS policies on staff_users already allow this.

-- 5. Ensure branches table has created_by column
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'branches' AND column_name = 'created_by'
  ) THEN
    ALTER TABLE branches ADD COLUMN created_by TEXT;
  END IF;
END $$;

-- 6. Ensure employee_credentials has a unique constraint on username for ON CONFLICT
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'employee_credentials'
      AND constraint_type = 'UNIQUE'
      AND constraint_name = 'employee_credentials_username_key'
  ) THEN
    ALTER TABLE employee_credentials ADD CONSTRAINT employee_credentials_username_key UNIQUE (username);
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL; -- constraint may already exist under a different name
END $$;
