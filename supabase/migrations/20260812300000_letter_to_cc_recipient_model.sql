-- Migration: Add To/CC recipient columns to branch_letters
-- Adds to_employee_id and to_employee_name for the primary "To" recipient
-- CC is derived from letter_recipients (all others)

-- Add columns if they don't exist
ALTER TABLE branch_letters
  ADD COLUMN IF NOT EXISTS to_employee_id TEXT,
  ADD COLUMN IF NOT EXISTS to_employee_name TEXT;

-- Update submit_branch_letter_v2 to accept optional to_employee parameters
-- Uses existing schema: letter_recipients has recipient_username, recipient_name, recipient_role, branch, delivery_status, delivered_at
CREATE OR REPLACE FUNCTION submit_branch_letter_v2(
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
BEGIN
  -- Get manager info
  SELECT id, branch INTO v_manager_id, v_manager_branch
  FROM staff_users
  WHERE username = p_created_by_username AND role = 'manager'
  LIMIT 1;

  IF v_manager_id IS NULL THEN
    RAISE EXCEPTION 'Only Branch Managers can submit letters';
  END IF;

  -- Validate branch matches manager's branch
  IF v_manager_branch != p_branch THEN
    RAISE EXCEPTION 'Branch mismatch: manager is authorized for % only', v_manager_branch;
  END IF;

  -- Duplicate check: same manager, same type, same date, within 30 seconds
  SELECT COUNT(*) INTO v_duplicate_count
  FROM branch_letters
  WHERE created_by_username = p_created_by_username
    AND letter_type = p_letter_type
    AND letter_date = p_letter_date
    AND branch = p_branch
    AND created_at > NOW() - INTERVAL '30 seconds';

  IF v_duplicate_count > 0 THEN
    RAISE EXCEPTION 'Duplicate submission detected. Please wait before submitting again.';
  END IF;

  -- Count recipients
  SELECT COUNT(*) INTO v_recipient_count
  FROM staff_users
  WHERE branch = p_branch
    AND role != 'manager'
    AND username != p_created_by_username
    AND is_active = true;

  -- Insert letter
  INSERT INTO branch_letters (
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
    recipient_name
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
    COALESCE(p_to_employee_name, '')
  )
  RETURNING id INTO v_letter_id;

  -- Find area manager for this branch
  SELECT username, full_name INTO v_area_manager_username, v_area_manager_name
  FROM staff_users
  WHERE role = 'area_manager'
    AND is_active = true
  LIMIT 1;

  -- Insert recipient records for all active branch employees (excluding manager)
  FOR v_emp IN
    SELECT id, username, full_name, role
    FROM staff_users
    WHERE branch = p_branch
      AND role != 'manager'
      AND username != p_created_by_username
      AND is_active = true
  LOOP
    INSERT INTO letter_recipients (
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
    INSERT INTO in_app_notifications (
      target_username,
      title,
      body,
      notification_type,
      is_read,
      sent_at
    ) VALUES (
      v_emp.username,
      CASE WHEN p_letter_type = 'recognition'
        THEN 'Recognition Letter'
        ELSE 'Underperformance Reminder'
      END,
      CASE WHEN p_letter_type = 'recognition'
        THEN 'You have received a Recognition Letter from ' || p_created_by_name
        ELSE 'You have received an Underperformance Reminder from ' || p_created_by_name
      END,
      'letter',
      FALSE,
      NOW()
    );
  END LOOP;

  -- Add area manager as recipient if found
  IF v_area_manager_username IS NOT NULL THEN
    INSERT INTO letter_recipients (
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

-- Grant execute permission
GRANT EXECUTE ON FUNCTION submit_branch_letter_v2 TO anon, authenticated;
