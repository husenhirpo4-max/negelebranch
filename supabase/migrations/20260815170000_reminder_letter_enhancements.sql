-- ============================================================
-- Reminder Letter Enhancements
-- 1. Add new letter types to branch_letters
-- 2. Reminder numbering per staff per type
-- 3. Manager edit/delete support
-- ============================================================

-- 1. Update letter_type constraint to allow new types
ALTER TABLE public.branch_letters
  DROP CONSTRAINT IF EXISTS branch_letters_letter_type_check;

-- 2. Add reminder_number column to track per-staff per-type count
ALTER TABLE public.branch_letters
  ADD COLUMN IF NOT EXISTS reminder_number INT NOT NULL DEFAULT 1;

-- 3. Add signature columns if not already present
ALTER TABLE public.branch_letters
  ADD COLUMN IF NOT EXISTS signature_url TEXT,
  ADD COLUMN IF NOT EXISTS signature_storage_path TEXT;

-- 4. Add DELETE policy for managers
DROP POLICY IF EXISTS "branch_letters_manager_delete" ON public.branch_letters;
CREATE POLICY "branch_letters_manager_delete"
ON public.branch_letters
FOR DELETE
TO anon, authenticated
USING (true);

-- 5. Function: get reminder number for a staff member + letter type
CREATE OR REPLACE FUNCTION public.get_reminder_number(
  p_to_employee_id TEXT,
  p_letter_type TEXT,
  p_branch TEXT
)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_count INT;
BEGIN
  -- Count previously SUBMITTED (status='sent') letters of this type to this employee
  SELECT COUNT(*) INTO v_count
  FROM public.branch_letters
  WHERE to_employee_id = p_to_employee_id
    AND letter_type = p_letter_type
    AND branch = p_branch
    AND status = 'sent';

  -- Next reminder number = count + 1
  RETURN v_count + 1;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_reminder_number TO anon, authenticated;

-- 6. Update submit_branch_letter_v2 to support new letter types and reminder numbering
CREATE OR REPLACE FUNCTION public.submit_branch_letter_v2(
  p_letter_type TEXT,
  p_letter_date TEXT,
  p_branch TEXT,
  p_created_by_username TEXT,
  p_created_by_name TEXT,
  p_letter_content TEXT,
  p_to_employee_id TEXT DEFAULT NULL,
  p_to_employee_name TEXT DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_letter_id TEXT;
  v_manager_id TEXT;
  v_manager_branch TEXT;
  v_area_manager_username TEXT;
  v_area_manager_name TEXT;
  v_duplicate_count INT;
  v_emp RECORD;
  v_recipient_count INT := 0;
  v_reminder_number INT := 1;
  v_valid_types TEXT[] := ARRAY[
    'recognition',
    'underperformance_reminder',
    'failure_to_submit_report',
    'false_reports',
    'low_engagement'
  ];
BEGIN
  -- Get manager info
  SELECT id, branch INTO v_manager_id, v_manager_branch
  FROM public.staff_users
  WHERE username = p_created_by_username AND role = 'manager'
  LIMIT 1;

  IF v_manager_id IS NULL THEN
    RAISE EXCEPTION 'Only Branch Managers can submit letters';
  END IF;

  -- Validate branch matches manager's branch
  IF v_manager_branch != p_branch THEN
    RAISE EXCEPTION 'Branch mismatch: manager is authorized for % only', v_manager_branch;
  END IF;

  -- Validate letter type
  IF NOT (p_letter_type = ANY(v_valid_types)) THEN
    RAISE EXCEPTION 'Invalid letter type: %', p_letter_type;
  END IF;

  -- Duplicate check: same manager, same type, same date, within 30 seconds
  SELECT COUNT(*) INTO v_duplicate_count
  FROM public.branch_letters
  WHERE created_by_username = p_created_by_username
    AND letter_type = p_letter_type
    AND letter_date = p_letter_date
    AND branch = p_branch
    AND created_at > NOW() - INTERVAL '30 seconds';

  IF v_duplicate_count > 0 THEN
    RAISE EXCEPTION 'Duplicate submission detected. Please wait before submitting again.';
  END IF;

  -- Calculate reminder number for reminder types (not recognition)
  IF p_letter_type != 'recognition' AND p_to_employee_id IS NOT NULL THEN
    SELECT COUNT(*) + 1 INTO v_reminder_number
    FROM public.branch_letters
    WHERE to_employee_id = p_to_employee_id
      AND letter_type = p_letter_type
      AND branch = p_branch
      AND status = 'sent';
  END IF;

  -- Count recipients
  SELECT COUNT(*) INTO v_recipient_count
  FROM public.staff_users
  WHERE branch = p_branch
    AND role != 'manager'
    AND username != p_created_by_username
    AND is_active = true;

  -- Insert letter
  INSERT INTO public.branch_letters (
    letter_type,
    letter_date,
    branch,
    created_by_username,
    created_by_name,
    letter_content,
    status,
    to_employee_id,
    to_employee_name,
    recipient_count,
    recipient_username,
    recipient_name,
    reminder_number
  ) VALUES (
    p_letter_type,
    p_letter_date,
    p_branch,
    p_created_by_username,
    p_created_by_name,
    p_letter_content,
    'sent',
    p_to_employee_id,
    p_to_employee_name,
    v_recipient_count + 1,
    COALESCE(p_to_employee_id, ''),
    COALESCE(p_to_employee_name, ''),
    v_reminder_number
  )
  RETURNING id INTO v_letter_id;

  -- Find area manager for this branch
  SELECT username, full_name INTO v_area_manager_username, v_area_manager_name
  FROM public.staff_users
  WHERE role = 'area_manager'
    AND is_active = true
  LIMIT 1;

  -- Insert recipient records for all active branch employees (excluding manager)
  FOR v_emp IN
    SELECT id, username, full_name, role
    FROM public.staff_users
    WHERE branch = p_branch
      AND role != 'manager'
      AND username != p_created_by_username
      AND is_active = true
  LOOP
    INSERT INTO public.letter_recipients (
      letter_id,
      recipient_username,
      recipient_name,
      recipient_role,
      branch,
      delivery_status,
      delivered_at
    ) VALUES (
      v_letter_id,
      v_emp.username,
      v_emp.full_name,
      v_emp.role,
      p_branch,
      'delivered',
      NOW()
    )
    ON CONFLICT DO NOTHING;

    -- Create in-app notification for each recipient
    INSERT INTO public.in_app_notifications (
      target_username,
      title,
      body,
      notification_type,
      is_read,
      sent_at
    ) VALUES (
      v_emp.username,
      CASE p_letter_type
        WHEN 'recognition' THEN 'Recognition Letter'
        WHEN 'underperformance_reminder' THEN 'Underperformance Reminder'
        WHEN 'failure_to_submit_report' THEN 'Reminder: Failure to Submit Report'
        WHEN 'false_reports' THEN 'Reminder: False Reports'
        WHEN 'low_engagement' THEN 'Reminder: Low Engagement'
        ELSE 'Official Letter'
      END,
      'You have received an official letter from ' || p_created_by_name,
      'letter',
      FALSE,
      NOW()
    );
  END LOOP;

  -- Add area manager as recipient if found
  IF v_area_manager_username IS NOT NULL THEN
    INSERT INTO public.letter_recipients (
      letter_id,
      recipient_username,
      recipient_name,
      recipient_role,
      branch,
      delivery_status,
      delivered_at
    ) VALUES (
      v_letter_id,
      v_area_manager_username,
      v_area_manager_name,
      'area_manager',
      p_branch,
      'delivered',
      NOW()
    )
    ON CONFLICT DO NOTHING;
  END IF;

  RETURN v_letter_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.submit_branch_letter_v2 TO anon, authenticated;

-- 7. Function: update (amend) a submitted letter — manager only, same branch
CREATE OR REPLACE FUNCTION public.update_branch_letter(
  p_letter_id TEXT,
  p_manager_username TEXT,
  p_letter_content TEXT,
  p_letter_date TEXT DEFAULT NULL,
  p_to_employee_name TEXT DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_letter_branch TEXT;
  v_manager_branch TEXT;
  v_manager_role TEXT;
BEGIN
  -- Get manager info
  SELECT branch, role INTO v_manager_branch, v_manager_role
  FROM public.staff_users
  WHERE username = p_manager_username AND is_active = true
  LIMIT 1;

  IF v_manager_branch IS NULL THEN
    RAISE EXCEPTION 'Manager not found: %', p_manager_username;
  END IF;

  IF v_manager_role != 'manager' THEN
    RAISE EXCEPTION 'Only Branch Managers can edit letters';
  END IF;

  -- Get letter branch
  SELECT branch INTO v_letter_branch
  FROM public.branch_letters
  WHERE id = p_letter_id
  LIMIT 1;

  IF v_letter_branch IS NULL THEN
    RAISE EXCEPTION 'Letter not found: %', p_letter_id;
  END IF;

  -- Validate branch match
  IF v_letter_branch != v_manager_branch THEN
    RAISE EXCEPTION 'Access denied: letter belongs to branch %', v_letter_branch;
  END IF;

  -- Update the letter
  UPDATE public.branch_letters
  SET
    letter_content = p_letter_content,
    letter_date = COALESCE(p_letter_date, letter_date),
    to_employee_name = COALESCE(p_to_employee_name, to_employee_name),
    updated_at = NOW()
  WHERE id = p_letter_id;

  RETURN TRUE;
END;
$$;

GRANT EXECUTE ON FUNCTION public.update_branch_letter TO anon, authenticated;

-- 8. Function: delete a submitted letter — manager only, same branch
CREATE OR REPLACE FUNCTION public.delete_branch_letter(
  p_letter_id TEXT,
  p_manager_username TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_letter_branch TEXT;
  v_manager_branch TEXT;
  v_manager_role TEXT;
BEGIN
  -- Get manager info
  SELECT branch, role INTO v_manager_branch, v_manager_role
  FROM public.staff_users
  WHERE username = p_manager_username AND is_active = true
  LIMIT 1;

  IF v_manager_branch IS NULL THEN
    RAISE EXCEPTION 'Manager not found: %', p_manager_username;
  END IF;

  IF v_manager_role != 'manager' THEN
    RAISE EXCEPTION 'Only Branch Managers can delete letters';
  END IF;

  -- Get letter branch
  SELECT branch INTO v_letter_branch
  FROM public.branch_letters
  WHERE id = p_letter_id
  LIMIT 1;

  IF v_letter_branch IS NULL THEN
    RAISE EXCEPTION 'Letter not found: %', p_letter_id;
  END IF;

  -- Validate branch match
  IF v_letter_branch != v_manager_branch THEN
    RAISE EXCEPTION 'Access denied: letter belongs to branch %', v_letter_branch;
  END IF;

  -- Delete recipients first
  DELETE FROM public.letter_recipients WHERE letter_id = p_letter_id;

  -- Delete the letter
  DELETE FROM public.branch_letters WHERE id = p_letter_id;

  RETURN TRUE;
END;
$$;

GRANT EXECUTE ON FUNCTION public.delete_branch_letter TO anon, authenticated;
