-- Migration: Improve duplicate validation response to include detail info
-- This migration ensures the check_and_register_branch_activity_detail function
-- returns a response that clearly identifies the duplicated detail.

-- Drop the old 7-parameter version to avoid overload ambiguity
DROP FUNCTION IF EXISTS public.check_and_register_branch_activity_detail(
  TEXT, TEXT, TEXT, TEXT, TEXT, DATE, TIMESTAMPTZ
);

-- Create the updated 8-parameter version with enriched duplicate response
CREATE OR REPLACE FUNCTION check_and_register_branch_activity_detail(
  p_branch TEXT,
  p_activity_type TEXT,
  p_activity_detail TEXT,
  p_username TEXT,
  p_employee_name TEXT,
  p_submission_date DATE,
  p_expires_at TIMESTAMPTZ,
  p_exclude_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_canonical_type TEXT;
  v_validation_days INT;
  v_cutoff_date DATE;
  v_existing_record RECORD;
  v_detail_lower TEXT;
BEGIN
  -- Normalize detail to lowercase for comparison
  v_detail_lower := lower(trim(p_activity_detail));

  -- Normalize activity type
  v_canonical_type := lower(trim(p_activity_type));
  v_canonical_type := replace(v_canonical_type, 'a-birr', 'a_birr');
  v_canonical_type := replace(v_canonical_type, ' ', '_');

  -- Determine validation window in days
  v_validation_days := CASE v_canonical_type
    WHEN 'cash_collection'    THEN 1
    WHEN 'account_opening'    THEN 365
    WHEN 'a_birr_recruitment' THEN 90
    WHEN 'a_birr_activation'  THEN 90
    WHEN 'card_recruitment'   THEN 90
    WHEN 'card_activation'    THEN 90
    WHEN 'biller_recruitment' THEN 365
    WHEN 'biller_activation'  THEN 30
    WHEN 'agent_activation'   THEN 30
    ELSE 1
  END;

  v_cutoff_date := p_submission_date - (v_validation_days || ' days')::INTERVAL;

  -- Check for existing duplicate from a DIFFERENT employee in the same branch
  SELECT *
  INTO v_existing_record
  FROM branch_activity_details
  WHERE branch = p_branch
    AND lower(trim(activity_type)) = v_canonical_type
    AND lower(trim(activity_detail)) = v_detail_lower
    AND submission_date > v_cutoff_date
    AND upper(username) != upper(p_username)
    AND (p_exclude_id IS NULL OR id != p_exclude_id)
  LIMIT 1;

  IF FOUND THEN
    -- Return detailed duplicate info: DUPLICATE:<activity_type>|<detail>|<employee_name>|<date>
    RETURN 'DUPLICATE:' || p_activity_type || '|' || p_activity_detail || '|' || COALESCE(v_existing_record.employee_name, 'another employee') || '|' || v_existing_record.submission_date::TEXT;
  END IF;

  -- No duplicate found — register this detail
  INSERT INTO branch_activity_details (
    branch,
    activity_type,
    activity_detail,
    username,
    employee_name,
    submission_date,
    expires_at,
    created_at
  ) VALUES (
    p_branch,
    p_activity_type,
    v_detail_lower,
    upper(p_username),
    p_employee_name,
    p_submission_date,
    p_expires_at,
    NOW()
  )
  ON CONFLICT DO NOTHING;

  RETURN 'OK';
END;
$$;

-- Grant execute to authenticated users
GRANT EXECUTE ON FUNCTION check_and_register_branch_activity_detail TO authenticated;
