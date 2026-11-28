-- Migration: Fix activity limits - apply CHECK constraints to correct table (activity_logs)
-- The previous migration 20260820162000 incorrectly referenced public.daily_reports
-- The correct table is public.activity_logs
-- Timestamp: 20260820163000

DO $$
BEGIN
  -- customer_base
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_customer_base_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_customer_base_max999
      CHECK (customer_base IS NULL OR (customer_base >= 0 AND customer_base <= 999));
  END IF;

  -- a_birr_pro_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_a_birr_pro_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_a_birr_pro_activation_max999
      CHECK (a_birr_pro_activation IS NULL OR (a_birr_pro_activation >= 0 AND a_birr_pro_activation <= 999));
  END IF;

  -- a_birr_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_a_birr_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_a_birr_activation_max999
      CHECK (a_birr_activation IS NULL OR (a_birr_activation >= 0 AND a_birr_activation <= 999));
  END IF;

  -- atm_card_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_atm_card_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_atm_card_activation_max999
      CHECK (atm_card_activation IS NULL OR (atm_card_activation >= 0 AND atm_card_activation <= 999));
  END IF;

  -- card_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_card_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_card_activation_max999
      CHECK (card_activation IS NULL OR (card_activation >= 0 AND card_activation <= 999));
  END IF;

  -- biller_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_biller_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_biller_activation_max999
      CHECK (biller_activation IS NULL OR (biller_activation >= 0 AND biller_activation <= 999));
  END IF;

  -- biller_recruitment
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_biller_recruitment_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_biller_recruitment_max999
      CHECK (biller_recruitment IS NULL OR (biller_recruitment >= 0 AND biller_recruitment <= 999));
  END IF;

  -- agent_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_agent_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_agent_activation_max999
      CHECK (agent_activation IS NULL OR (agent_activation >= 0 AND agent_activation <= 999));
  END IF;

  -- pos_activation
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_pos_activation_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_pos_activation_max999
      CHECK (pos_activation IS NULL OR (pos_activation >= 0 AND pos_activation <= 999));
  END IF;

  -- signature_captured
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_signature_captured_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_signature_captured_max999
      CHECK (signature_captured IS NULL OR (signature_captured >= 0 AND signature_captured <= 999));
  END IF;

  -- e_school
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_activity_logs_e_school_max999'
    AND table_name = 'activity_logs'
  ) THEN
    ALTER TABLE public.activity_logs
      ADD CONSTRAINT chk_activity_logs_e_school_max999
      CHECK (e_school IS NULL OR (e_school >= 0 AND e_school <= 999));
  END IF;

END $$;

-- Update the server-side validation function to reference correct table context
-- (function itself is table-agnostic, just re-create to ensure it exists correctly)
CREATE OR REPLACE FUNCTION public.validate_activity_limits(
  p_customer_base NUMERIC DEFAULT NULL,
  p_a_birr_pro_activation NUMERIC DEFAULT NULL,
  p_a_birr_activation NUMERIC DEFAULT NULL,
  p_atm_card_activation NUMERIC DEFAULT NULL,
  p_card_activation NUMERIC DEFAULT NULL,
  p_biller_activation NUMERIC DEFAULT NULL,
  p_biller_recruitment NUMERIC DEFAULT NULL,
  p_agent_activation NUMERIC DEFAULT NULL,
  p_pos_activation NUMERIC DEFAULT NULL,
  p_signature_captured NUMERIC DEFAULT NULL,
  p_e_school NUMERIC DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_errors TEXT[] := '{}';
BEGIN
  IF p_customer_base IS NOT NULL AND (p_customer_base < 0 OR p_customer_base > 999) THEN
    v_errors := array_append(v_errors, 'Customer Base must be 0-999');
  END IF;
  IF p_a_birr_pro_activation IS NOT NULL AND (p_a_birr_pro_activation < 0 OR p_a_birr_pro_activation > 999) THEN
    v_errors := array_append(v_errors, 'A-Birr Recruitment must be 0-999');
  END IF;
  IF p_a_birr_activation IS NOT NULL AND (p_a_birr_activation < 0 OR p_a_birr_activation > 999) THEN
    v_errors := array_append(v_errors, 'A-Birr Activation must be 0-999');
  END IF;
  IF p_atm_card_activation IS NOT NULL AND (p_atm_card_activation < 0 OR p_atm_card_activation > 999) THEN
    v_errors := array_append(v_errors, 'Card Recruitment must be 0-999');
  END IF;
  IF p_card_activation IS NOT NULL AND (p_card_activation < 0 OR p_card_activation > 999) THEN
    v_errors := array_append(v_errors, 'Card Activation must be 0-999');
  END IF;
  IF p_biller_activation IS NOT NULL AND (p_biller_activation < 0 OR p_biller_activation > 999) THEN
    v_errors := array_append(v_errors, 'Biller Activation must be 0-999');
  END IF;
  IF p_biller_recruitment IS NOT NULL AND (p_biller_recruitment < 0 OR p_biller_recruitment > 999) THEN
    v_errors := array_append(v_errors, 'Biller Recruitment must be 0-999');
  END IF;
  IF p_agent_activation IS NOT NULL AND (p_agent_activation < 0 OR p_agent_activation > 999) THEN
    v_errors := array_append(v_errors, 'Agent Activation must be 0-999');
  END IF;
  IF p_pos_activation IS NOT NULL AND (p_pos_activation < 0 OR p_pos_activation > 999) THEN
    v_errors := array_append(v_errors, 'POS Activation must be 0-999');
  END IF;
  IF p_signature_captured IS NOT NULL AND (p_signature_captured < 0 OR p_signature_captured > 999) THEN
    v_errors := array_append(v_errors, 'Signature Captured must be 0-999');
  END IF;
  IF p_e_school IS NOT NULL AND (p_e_school < 0 OR p_e_school > 999) THEN
    v_errors := array_append(v_errors, 'E-School must be 0-999');
  END IF;

  IF array_length(v_errors, 1) > 0 THEN
    RETURN jsonb_build_object('valid', false, 'errors', to_jsonb(v_errors));
  END IF;
  RETURN jsonb_build_object('valid', true, 'errors', '[]'::jsonb);
END;
$$;

-- Remove Account Opening and Collection from mapping_requests allowed activity types
-- (idempotent - only adds if not already present)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'chk_mapping_activity_no_account_opening_collection'
    AND table_name = 'mapping_requests'
  ) THEN
    ALTER TABLE public.mapping_requests
      ADD CONSTRAINT chk_mapping_activity_no_account_opening_collection
      CHECK (activity_type NOT IN ('Account Opening', 'Collection'));
  END IF;
END $$;

-- Add/replace the function to get the latest branch letter for an employee
CREATE OR REPLACE FUNCTION public.get_latest_branch_letter_for_employee(
  p_username TEXT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_letter JSONB;
  v_user_branch TEXT;
BEGIN
  -- Get the employee's branch
  SELECT branch INTO v_user_branch
  FROM public.staff_users
  WHERE username = p_username
  LIMIT 1;

  IF v_user_branch IS NULL THEN
    RETURN NULL;
  END IF;

  -- Get the latest letter sent to this employee (via letter_recipients)
  SELECT jsonb_build_object(
    'id', bl.id,
    'letter_type', bl.letter_type,
    'letter_date', bl.letter_date,
    'letter_content', bl.letter_content,
    'created_by_name', bl.created_by_name,
    'created_by_username', bl.created_by_username,
    'branch', bl.branch,
    'created_at', bl.created_at,
    'is_read', COALESCE(lr.is_read, false)
  ) INTO v_letter
  FROM public.branch_letters bl
  LEFT JOIN public.letter_recipients lr
    ON lr.letter_id = bl.id AND lr.recipient_username = p_username
  WHERE bl.branch = v_user_branch
    AND (
      lr.recipient_username = p_username
      OR bl.created_by_username = p_username
    )
  ORDER BY bl.created_at DESC
  LIMIT 1;

  RETURN v_letter;
END;
$$;
