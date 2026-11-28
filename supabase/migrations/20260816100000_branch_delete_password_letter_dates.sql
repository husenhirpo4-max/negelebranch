-- ============================================================
-- Migration: Branch Delete + Password Reset + Letter Dates
-- ============================================================

-- 1. Add from_date / to_date columns to branch_letters
ALTER TABLE public.branch_letters
  ADD COLUMN IF NOT EXISTS from_date TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS to_date   TEXT DEFAULT '';

-- 2. Drop any existing overloads of delete_branch / reset_manager_password / reset_exception_user_password
DROP FUNCTION IF EXISTS public.delete_branch(TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.reset_manager_password(TEXT, TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.reset_exception_user_password(TEXT, TEXT) CASCADE;

-- 3. delete_branch RPC
--    Deletes a branch and all related records.
--    Only super_admin (hussienh) is authorised.
CREATE OR REPLACE FUNCTION public.delete_branch(
  p_branch_name TEXT,
  p_requester_username TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_requester_role TEXT;
  v_branch_id      TEXT;
BEGIN
  -- Verify requester is super_admin
  SELECT role INTO v_requester_role
  FROM public.staff_users
  WHERE UPPER(username) = UPPER(p_requester_username)
    AND is_active = TRUE
  LIMIT 1;

  IF v_requester_role IS NULL THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Requester not found');
  END IF;

  IF v_requester_role NOT IN ('super_admin') AND UPPER(p_requester_username) != 'HUSSIENH' THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Only Super Administrator can delete branches');
  END IF;

  -- Get branch id
  SELECT id INTO v_branch_id
  FROM public.branches
  WHERE branch_name = p_branch_name
  LIMIT 1;

  IF v_branch_id IS NULL THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Branch not found');
  END IF;

  -- Delete related records in order (FK safe)
  -- 1. letter_recipients for letters in this branch
  DELETE FROM public.letter_recipients
  WHERE letter_id IN (
    SELECT id FROM public.branch_letters WHERE branch = p_branch_name
  );

  -- 2. branch_letters
  DELETE FROM public.branch_letters WHERE branch = p_branch_name;

  -- 3. branch_exception_users
  DELETE FROM public.branch_exception_users WHERE branch_name = p_branch_name;

  -- 4. mapping_requests
  DELETE FROM public.mapping_requests WHERE branch = p_branch_name;

  -- 5. activity_approvals
  DELETE FROM public.activity_approvals WHERE branch = p_branch_name;

  -- 6. activity_logs
  DELETE FROM public.activity_logs WHERE branch = p_branch_name;

  -- 7. staff_users (deactivate rather than hard-delete to preserve audit trail)
  UPDATE public.staff_users
  SET is_active = FALSE,
      deleted_at = NOW()
  WHERE branch = p_branch_name
    AND UPPER(username) != UPPER(p_requester_username);

  -- 8. active_sessions for branch users
  DELETE FROM public.active_sessions
  WHERE user_id IN (
    SELECT id FROM public.staff_users WHERE branch = p_branch_name
  );

  -- 9. Delete the branch itself
  DELETE FROM public.branches WHERE branch_name = p_branch_name;

  -- 10. Audit log
  INSERT INTO public.audit_log (action, table_name, record_id, manager_username, manager_name, reason, branch_name)
  VALUES ('DELETE_BRANCH', 'branches', v_branch_id, p_requester_username, p_requester_username, 'Branch deleted by super_admin', p_branch_name);

  RETURN jsonb_build_object('success', TRUE, 'branch_name', p_branch_name);

EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', FALSE, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION public.delete_branch(TEXT, TEXT) TO anon, authenticated;

-- 4. reset_manager_password RPC
--    Resets the branch manager's password in staff_users + employee_credentials.
--    Only super_admin is authorised.
CREATE OR REPLACE FUNCTION public.reset_manager_password(
  p_branch_name        TEXT,
  p_new_password       TEXT,
  p_requester_username TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_requester_role TEXT;
  v_mgr_username   TEXT;
  v_mgr_id         TEXT;
BEGIN
  -- Verify requester
  SELECT role INTO v_requester_role
  FROM public.staff_users
  WHERE UPPER(username) = UPPER(p_requester_username)
    AND is_active = TRUE
  LIMIT 1;

  IF v_requester_role NOT IN ('super_admin') AND UPPER(p_requester_username) != 'HUSSIENH' THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Only Super Administrator can reset passwords');
  END IF;

  IF p_new_password IS NULL OR LENGTH(TRIM(p_new_password)) < 4 THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Password must be at least 4 characters');
  END IF;

  -- Get manager for this branch
  SELECT id, username INTO v_mgr_id, v_mgr_username
  FROM public.staff_users
  WHERE branch = p_branch_name
    AND role = 'manager'
    AND is_active = TRUE
  LIMIT 1;

  IF v_mgr_username IS NULL THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'No active manager found for branch: ' || p_branch_name);
  END IF;

  -- Update password in staff_users
  UPDATE public.staff_users
  SET password_hash = TRIM(p_new_password),
      updated_at    = NOW()
  WHERE id = v_mgr_id;

  -- Update in employee_credentials (best-effort)
  UPDATE public.employee_credentials
  SET plain_password = TRIM(p_new_password),
      updated_at     = NOW()
  WHERE UPPER(username) = UPPER(v_mgr_username);

  -- Invalidate all active sessions for this manager
  DELETE FROM public.active_sessions WHERE user_id = v_mgr_id;

  -- Audit log
  INSERT INTO public.audit_log (action, table_name, record_id, manager_username, manager_name, reason, branch_name, employee_name)
  VALUES ('RESET_MANAGER_PASSWORD', 'staff_users', v_mgr_id, p_requester_username, p_requester_username, 'Password reset by super_admin', p_branch_name, v_mgr_username);

  RETURN jsonb_build_object('success', TRUE, 'manager_username', v_mgr_username);

EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', FALSE, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION public.reset_manager_password(TEXT, TEXT, TEXT) TO anon, authenticated;

-- 5. reset_exception_user_password RPC
CREATE OR REPLACE FUNCTION public.reset_exception_user_password(
  p_branch_name        TEXT,
  p_new_password       TEXT,
  p_requester_username TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_requester_role TEXT;
  v_exc_username   TEXT;
  v_exc_id         TEXT;
BEGIN
  -- Verify requester
  SELECT role INTO v_requester_role
  FROM public.staff_users
  WHERE UPPER(username) = UPPER(p_requester_username)
    AND is_active = TRUE
  LIMIT 1;

  IF v_requester_role NOT IN ('super_admin') AND UPPER(p_requester_username) != 'HUSSIENH' THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Only Super Administrator can reset passwords');
  END IF;

  IF p_new_password IS NULL OR LENGTH(TRIM(p_new_password)) < 4 THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'Password must be at least 4 characters');
  END IF;

  -- Get exception username for this branch
  SELECT exception_username INTO v_exc_username
  FROM public.branch_exception_users
  WHERE branch_name = p_branch_name
  LIMIT 1;

  IF v_exc_username IS NULL THEN
    RETURN jsonb_build_object('success', FALSE, 'error', 'No exception user found for branch: ' || p_branch_name);
  END IF;

  -- Get user id
  SELECT id INTO v_exc_id
  FROM public.staff_users
  WHERE UPPER(username) = UPPER(v_exc_username)
  LIMIT 1;

  -- Update password in staff_users
  UPDATE public.staff_users
  SET password_hash = TRIM(p_new_password),
      updated_at    = NOW()
  WHERE UPPER(username) = UPPER(v_exc_username);

  -- Update in employee_credentials (best-effort)
  UPDATE public.employee_credentials
  SET plain_password = TRIM(p_new_password),
      updated_at     = NOW()
  WHERE UPPER(username) = UPPER(v_exc_username);

  -- Invalidate sessions
  IF v_exc_id IS NOT NULL THEN
    DELETE FROM public.active_sessions WHERE user_id = v_exc_id;
  END IF;

  -- Audit log
  INSERT INTO public.audit_log (action, table_name, record_id, manager_username, manager_name, reason, branch_name, employee_name)
  VALUES ('RESET_EXCEPTION_USER_PASSWORD', 'staff_users', COALESCE(v_exc_id, ''), p_requester_username, p_requester_username, 'Exception user password reset by super_admin', p_branch_name, v_exc_username);

  RETURN jsonb_build_object('success', TRUE, 'exception_username', v_exc_username);

EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', FALSE, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION public.reset_exception_user_password(TEXT, TEXT, TEXT) TO anon, authenticated;

-- 6. Update submit_branch_letter_v2 to accept and store from_date / to_date
--    Drop all known overloads first
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;

CREATE OR REPLACE FUNCTION public.submit_branch_letter_v2(
  p_letter_type            TEXT,
  p_letter_date            TEXT,
  p_branch                 TEXT,
  p_created_by_username    TEXT,
  p_created_by_name        TEXT,
  p_letter_content         TEXT,
  p_to_employee_id         TEXT    DEFAULT NULL,
  p_to_employee_name       TEXT    DEFAULT NULL,
  p_signature_url          TEXT    DEFAULT NULL,
  p_signature_storage_path TEXT    DEFAULT NULL,
  p_from_date              TEXT    DEFAULT NULL,
  p_to_date                TEXT    DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_submitter_role   TEXT;
  v_submitter_branch TEXT;
  v_letter_id        TEXT;
  v_reminder_number  INT;
  v_emp              RECORD;
BEGIN
  -- Authorisation: only manager or super_admin
  SELECT role, branch INTO v_submitter_role, v_submitter_branch
  FROM public.staff_users
  WHERE UPPER(username) = UPPER(p_created_by_username)
    AND is_active = TRUE
  LIMIT 1;

  IF v_submitter_role IS NULL THEN
    RAISE EXCEPTION 'P0001: Submitter not found or inactive';
  END IF;

  IF v_submitter_role NOT IN ('manager', 'super_admin') THEN
    RAISE EXCEPTION 'P0001: Only Branch Managers can submit letters';
  END IF;

  -- Branch isolation
  IF v_submitter_branch != p_branch THEN
    RAISE EXCEPTION 'P0001: Branch authorization failed — you are authorized for % only', v_submitter_branch;
  END IF;

  -- Reminder number
  SELECT COALESCE(MAX(reminder_number), 0) + 1 INTO v_reminder_number
  FROM public.branch_letters
  WHERE letter_type = p_letter_type
    AND to_employee_id = p_to_employee_id
    AND branch = p_branch;

  -- Insert letter
  INSERT INTO public.branch_letters (
    letter_type, letter_date, branch,
    created_by_username, created_by_name,
    letter_content, to_employee_id, to_employee_name,
    signature_url, signature_storage_path, signature_snapshot_url,
    reminder_number, submitted_by_profile_id,
    from_date, to_date
  )
  VALUES (
    p_letter_type, p_letter_date, p_branch,
    p_created_by_username, p_created_by_name,
    p_letter_content, p_to_employee_id, p_to_employee_name,
    COALESCE(p_signature_url, ''), COALESCE(p_signature_storage_path, ''), p_signature_url,
    v_reminder_number,
    (SELECT id FROM public.staff_users WHERE UPPER(username) = UPPER(p_created_by_username) LIMIT 1),
    COALESCE(p_from_date, ''), COALESCE(p_to_date, '')
  )
  RETURNING id INTO v_letter_id;

  -- Insert recipients: all active branch employees
  FOR v_emp IN
    SELECT username, full_name, role
    FROM public.staff_users
    WHERE branch = p_branch
      AND is_active = TRUE
      AND role NOT IN ('manager', 'super_admin', 'director', 'area_manager')
  LOOP
    INSERT INTO public.letter_recipients (
      letter_id, recipient_username, recipient_name, recipient_role, branch
    ) VALUES (
      v_letter_id, v_emp.username, v_emp.full_name, v_emp.role, p_branch
    );
  END LOOP;

  RETURN v_letter_id;

EXCEPTION WHEN OTHERS THEN
  RAISE;
END;
$func$;

GRANT EXECUTE ON FUNCTION public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) TO anon, authenticated;
