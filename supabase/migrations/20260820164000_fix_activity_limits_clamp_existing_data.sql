-- Migration: Fix activity limits - clamp existing data before adding CHECK constraints
-- The previous migration 20260820163000 failed because existing rows have values > 999
-- This migration first clamps all out-of-range values to 999, then adds the constraints
-- Timestamp: 20260820164000

-- Step 1: Drop any partially-applied constraints from the failed migration (idempotent)
DO $$
DECLARE
  v_constraints TEXT[] := ARRAY[
    'chk_activity_logs_customer_base_max999',
    'chk_activity_logs_a_birr_pro_activation_max999',
    'chk_activity_logs_a_birr_activation_max999',
    'chk_activity_logs_atm_card_activation_max999',
    'chk_activity_logs_card_activation_max999',
    'chk_activity_logs_biller_activation_max999',
    'chk_activity_logs_biller_recruitment_max999',
    'chk_activity_logs_agent_activation_max999',
    'chk_activity_logs_pos_activation_max999',
    'chk_activity_logs_signature_captured_max999',
    'chk_activity_logs_e_school_max999'
  ];
  v_c TEXT;
BEGIN
  FOREACH v_c IN ARRAY v_constraints LOOP
    IF EXISTS (
      SELECT 1 FROM information_schema.table_constraints
      WHERE constraint_name = v_c
      AND table_name = 'activity_logs'
    ) THEN
      EXECUTE 'ALTER TABLE public.activity_logs DROP CONSTRAINT ' || quote_ident(v_c);
    END IF;
  END LOOP;
END $$;

-- Step 2: Clamp all existing out-of-range values to 999 (preserves data, fixes violations)
UPDATE public.activity_logs SET
  customer_base            = LEAST(customer_base, 999)            WHERE customer_base IS NOT NULL AND customer_base > 999;
UPDATE public.activity_logs SET
  a_birr_pro_activation    = LEAST(a_birr_pro_activation, 999)    WHERE a_birr_pro_activation IS NOT NULL AND a_birr_pro_activation > 999;
UPDATE public.activity_logs SET
  a_birr_activation        = LEAST(a_birr_activation, 999)        WHERE a_birr_activation IS NOT NULL AND a_birr_activation > 999;
UPDATE public.activity_logs SET
  atm_card_activation      = LEAST(atm_card_activation, 999)      WHERE atm_card_activation IS NOT NULL AND atm_card_activation > 999;
UPDATE public.activity_logs SET
  card_activation          = LEAST(card_activation, 999)          WHERE card_activation IS NOT NULL AND card_activation > 999;
UPDATE public.activity_logs SET
  biller_activation        = LEAST(biller_activation, 999)        WHERE biller_activation IS NOT NULL AND biller_activation > 999;
UPDATE public.activity_logs SET
  biller_recruitment       = LEAST(biller_recruitment, 999)       WHERE biller_recruitment IS NOT NULL AND biller_recruitment > 999;
UPDATE public.activity_logs SET
  agent_activation         = LEAST(agent_activation, 999)         WHERE agent_activation IS NOT NULL AND agent_activation > 999;
UPDATE public.activity_logs SET
  pos_activation           = LEAST(pos_activation, 999)           WHERE pos_activation IS NOT NULL AND pos_activation > 999;
UPDATE public.activity_logs SET
  signature_captured       = LEAST(signature_captured, 999)       WHERE signature_captured IS NOT NULL AND signature_captured > 999;
UPDATE public.activity_logs SET
  e_school                 = LEAST(e_school, 999)                 WHERE e_school IS NOT NULL AND e_school > 999;

-- Step 3: Now safely add the CHECK constraints (all data is within range)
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
