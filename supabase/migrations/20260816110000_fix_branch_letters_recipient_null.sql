-- Migration: Fix recipient_username NOT NULL constraint in branch_letters
-- The new multi-recipient model stores recipients in letter_recipients table.
-- recipient_username / recipient_name on branch_letters are legacy columns
-- that must be nullable to support the new distribution model.

-- Step 1: Make recipient_username and recipient_name nullable
ALTER TABLE public.branch_letters
  ALTER COLUMN recipient_username DROP NOT NULL;

ALTER TABLE public.branch_letters
  ALTER COLUMN recipient_name DROP NOT NULL;

-- Step 2: Drop all known overloads of submit_branch_letter_v2 before recreating
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT,TEXT) CASCADE;

-- Step 3: Recreate submit_branch_letter_v2 with recipient_username/recipient_name populated
CREATE OR REPLACE FUNCTION public.submit_branch_letter_v2(
  p_letter_type            TEXT,
  p_letter_date            TEXT,
  p_branch                 TEXT,
  p_created_by_username    TEXT,
  p_created_by_name        TEXT,
  p_letter_content         TEXT,
  p_to_employee_id         TEXT DEFAULT NULL,
  p_to_employee_name       TEXT DEFAULT NULL,
  p_signature_url          TEXT DEFAULT NULL,
  p_signature_storage_path TEXT DEFAULT NULL,
  p_from_date              TEXT DEFAULT NULL,
  p_to_date                TEXT DEFAULT NULL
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
  v_recipient_username TEXT;
  v_recipient_name     TEXT;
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

  -- Resolve recipient_username from to_employee_id if not directly provided
  IF p_to_employee_id IS NOT NULL AND p_to_employee_id != '' THEN
    SELECT username, full_name
    INTO v_recipient_username, v_recipient_name
    FROM public.staff_users
    WHERE id = p_to_employee_id
      AND is_active = TRUE
    LIMIT 1;
  END IF;

  -- Fallback: use to_employee_name as recipient_name if lookup failed
  IF v_recipient_name IS NULL AND p_to_employee_name IS NOT NULL AND p_to_employee_name != '' THEN
    v_recipient_name := p_to_employee_name;
  END IF;

  -- Reminder number
  SELECT COALESCE(MAX(reminder_number), 0) + 1 INTO v_reminder_number
  FROM public.branch_letters
  WHERE letter_type = p_letter_type
    AND to_employee_id = p_to_employee_id
    AND branch = p_branch;

  -- Insert letter — recipient_username/recipient_name now populated (or NULL if no specific recipient)
  INSERT INTO public.branch_letters (
    letter_type, letter_date, branch,
    created_by_username, created_by_name,
    letter_content, to_employee_id, to_employee_name,
    recipient_username, recipient_name,
    signature_url, signature_storage_path, signature_snapshot_url,
    reminder_number, submitted_by_profile_id,
    from_date, to_date
  )
  VALUES (
    p_letter_type, p_letter_date, p_branch,
    p_created_by_username, p_created_by_name,
    p_letter_content, p_to_employee_id, p_to_employee_name,
    v_recipient_username, v_recipient_name,
    COALESCE(p_signature_url, ''), COALESCE(p_signature_storage_path, ''), p_signature_url,
    v_reminder_number,
    (SELECT id FROM public.staff_users WHERE UPPER(username) = UPPER(p_created_by_username) LIMIT 1),
    COALESCE(p_from_date, ''), COALESCE(p_to_date, '')
  )
  RETURNING id INTO v_letter_id;

  -- Insert recipients: all active branch employees (excluding managers/admins)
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
