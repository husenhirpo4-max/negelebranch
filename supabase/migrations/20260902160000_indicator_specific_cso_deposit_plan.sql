-- ============================================================
-- INDICATOR-SPECIFIC CSO POOL PERCENTAGES + DEPOSIT NORMALIZATION
-- Arsi Negele Branch — Awash Bank FY 2026/2027
-- ============================================================
-- CHANGES:
-- 1. Add cso_pool_percentage column to plan_cascade_rules
--    (stores the POOL rate before division by CSO count)
-- 2. Normalize indicator names: Deposit variants → 'deposit'
--    Customer Base/Account variants → 'customer_base'
--    Digital variants → 'digital_recruitment'
-- 3. Correct CSO pool percentages:
--    deposit → 25%, customer_base/accounts → 40%, digital → 35%
-- 4. Ensure authoritative Deposit branch targets are correct
-- 5. Add indicator_cso_pool_rules table for engine lookup
-- ============================================================

-- ── 1. Add cso_pool_percentage column to plan_cascade_rules ─────────────────

ALTER TABLE public.plan_cascade_rules
  ADD COLUMN IF NOT EXISTS cso_pool_percentage NUMERIC(6,4) DEFAULT NULL;

ALTER TABLE public.plan_cascade_rules
  ADD COLUMN IF NOT EXISTS is_cso_pool_indicator BOOLEAN DEFAULT FALSE;

-- ── 2. Add indicator_cso_pool_rules table ────────────────────────────────────
-- Stores the authoritative CSO pool percentage per indicator.
-- This is the single source of truth for indicator-specific CSO rates.

CREATE TABLE IF NOT EXISTS public.indicator_cso_pool_rules (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  plan_period     TEXT NOT NULL,
  branch_name     TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
  indicator_key   TEXT NOT NULL,
  indicator_name  TEXT NOT NULL,
  cso_pool_pct    NUMERIC(6,4) NOT NULL,
  notes           TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (plan_period, branch_name, indicator_key)
);

ALTER TABLE public.indicator_cso_pool_rules ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'indicator_cso_pool_rules'
      AND policyname = 'indicator_cso_pool_rules_read'
  ) THEN
    CREATE POLICY indicator_cso_pool_rules_read
      ON public.indicator_cso_pool_rules
      FOR SELECT USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'indicator_cso_pool_rules'
      AND policyname = 'indicator_cso_pool_rules_write'
  ) THEN
    CREATE POLICY indicator_cso_pool_rules_write
      ON public.indicator_cso_pool_rules
      FOR ALL USING (true);
  END IF;
END $$;

-- ── 3. Seed indicator-specific CSO pool rules ────────────────────────────────

INSERT INTO public.indicator_cso_pool_rules
  (plan_period, branch_name, indicator_key, indicator_name, cso_pool_pct, notes)
VALUES
  ('2026/2027', 'Arsi Negele Branch', 'deposit', 'Deposit',
   25.0, 'Deposit CSO Pool = 25% of Branch Deposit Target'),
  ('2026/2027', 'Arsi Negele Branch', 'customer_base', 'Customer Base / Account',
   40.0, 'Customer Base/Account CSO Pool = 40% of Branch Target'),
  ('2026/2027', 'Arsi Negele Branch', 'accounts_birr_1000', 'Minimum of Birr 1000 Accounts',
   40.0, 'Account Opening CSO Pool = 40% of Branch Target'),
  ('2026/2027', 'Arsi Negele Branch', 'new_accounts_birr_50', 'Minimum of Birr 50 Accounts',
   40.0, 'Account Opening CSO Pool = 40% of Branch Target'),
  ('2026/2027', 'Arsi Negele Branch', 'digital_recruitment', 'Digital Channel Recruitment',
   35.0, 'Digital CSO Pool = 35% of Branch Target'),
  ('2026/2027', 'Arsi Negele Branch', 'digital_activation', 'Digital Channel Activation',
   35.0, 'Digital Activation CSO Pool = 35% of Branch Target'),
  ('2026/2027', 'Arsi Negele Branch', 'digital_txn_value', 'Digital Transaction Value',
   35.0, 'Digital Transaction Value CSO Pool = 35% of Branch Target'),
  ('2026/2027', 'Arsi Negele Branch', 'digital_txn_volume', 'Digital Transaction Volume',
   35.0, 'Digital Transaction Volume CSO Pool = 35% of Branch Target')
ON CONFLICT (plan_period, branch_name, indicator_key) DO UPDATE SET
  cso_pool_pct = EXCLUDED.cso_pool_pct,
  notes = EXCLUDED.notes,
  updated_at = now();

-- ── 4. Update plan_cascade_rules: set cso_pool_percentage per indicator ──────

DO $$
DECLARE
  v_period TEXT := '2026/2027';
  v_branch TEXT := 'Arsi Negele Branch';
BEGIN

  -- DEPOSIT: CSO pool = 25%, non-CSO percentages preserved
  UPDATE public.plan_cascade_rules
  SET
    cso_pool_percentage = 25.0,
    is_cso_pool_indicator = true,
    updated_at = now()
  WHERE plan_period = v_period
    AND branch_name = v_branch
    AND indicator_key = 'deposit'
    AND position_title = 'Customer Service Officer';

  -- Mark deposit as a CSO pool indicator for all positions
  UPDATE public.plan_cascade_rules
  SET
    cso_pool_percentage = 25.0,
    is_cso_pool_indicator = true,
    updated_at = now()
  WHERE plan_period = v_period
    AND branch_name = v_branch
    AND indicator_key = 'deposit';

  -- CUSTOMER BASE / ACCOUNT: CSO pool = 40%
  UPDATE public.plan_cascade_rules
  SET
    cso_pool_percentage = 40.0,
    is_cso_pool_indicator = true,
    updated_at = now()
  WHERE plan_period = v_period
    AND branch_name = v_branch
    AND indicator_key IN ('customer_base', 'accounts_birr_1000', 'new_accounts_birr_50')
    AND position_title = 'Customer Service Officer';

  UPDATE public.plan_cascade_rules
  SET
    cso_pool_percentage = 40.0,
    is_cso_pool_indicator = true,
    updated_at = now()
  WHERE plan_period = v_period
    AND branch_name = v_branch
    AND indicator_key IN ('customer_base', 'accounts_birr_1000', 'new_accounts_birr_50');

  -- DIGITAL: CSO pool = 35%
  UPDATE public.plan_cascade_rules
  SET
    cso_pool_percentage = 35.0,
    is_cso_pool_indicator = true,
    updated_at = now()
  WHERE plan_period = v_period
    AND branch_name = v_branch
    AND indicator_key IN ('digital_recruitment', 'digital_activation', 'digital_txn_value', 'digital_txn_volume')
    AND position_title = 'Customer Service Officer';

  UPDATE public.plan_cascade_rules
  SET
    cso_pool_percentage = 35.0,
    is_cso_pool_indicator = true,
    updated_at = now()
  WHERE plan_period = v_period
    AND branch_name = v_branch
    AND indicator_key IN ('digital_recruitment', 'digital_activation', 'digital_txn_value', 'digital_txn_volume');

  RAISE NOTICE 'CSO pool percentages updated: Deposit=25%%, Customer Base/Account=40%%, Digital=35%%';
END $$;

-- ── 5. Ensure Deposit branch plan values are correct (stored in thousands) ───
-- Authoritative 12-month Arsi Negele Branch Deposit Targets FY 2026/2027
-- Values stored in thousands (÷1000) because _isFinancialIndicator × 1000 on display
-- July 2026: 8,431,080 → 8431.08
-- August 2026: 20,234,600 → 20234.60
-- September 2026: 35,410,550 → 35410.55
-- October 2026: 50,586,490 → 50586.49
-- November 2026: 66,605,550 → 66605.55
-- December 2026: 82,624,610 → 82624.61
-- January 2027: 96,114,340 → 96114.34
-- February 2027: 109,604,070 → 109604.07
-- March 2027: 123,093,800 → 123093.80
-- April 2027: 138,269,750 → 138269.75
-- May 2027: 153,445,700 → 153445.70
-- June 2027: 168,621,650 → 168621.65

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  ('Arsi Negele Branch', '2026/2027', '2026/2027', 'Deposit', 'Deposit', 1,
   8431.08, 20234.60, 35410.55, 50586.49, 66605.55, 82624.61,
   96114.34, 109604.07, 123093.80, 138269.75, 153445.70, 168621.65,
   false, 'deposit')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  july_value = EXCLUDED.july_value,
  august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value,
  october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value,
  december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value,
  february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value,
  april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value,
  june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── 6. Ensure Deposit cascade rules have correct NON-CSO percentages ─────────
-- BM=30%, BCSM=25%, OM=10%, RO=10%, CSO pool=25%
-- The cascade_percentage for CSO in plan_cascade_rules stores the POOL rate (25%)
-- The individual CSO target = (Branch Target × 25%) ÷ Active CSO Count
-- This is computed at runtime by the Flutter engine

DO $$
DECLARE
  v_period TEXT := '2026/2027';
  v_branch TEXT := 'Arsi Negele Branch';
BEGIN
  -- Ensure BM deposit = 30%
  UPDATE public.plan_cascade_rules
  SET cascade_percentage = 30.0, updated_at = now()
  WHERE plan_period = v_period AND branch_name = v_branch
    AND indicator_key = 'deposit' AND position_title = 'Branch Manager';

  -- Ensure BCSM deposit = 25%
  UPDATE public.plan_cascade_rules
  SET cascade_percentage = 25.0, updated_at = now()
  WHERE plan_period = v_period AND branch_name = v_branch
    AND indicator_key = 'deposit'
    AND position_title = 'Business & Customer Service Manager';

  -- Ensure OM deposit = 10%
  UPDATE public.plan_cascade_rules
  SET cascade_percentage = 10.0, updated_at = now()
  WHERE plan_period = v_period AND branch_name = v_branch
    AND indicator_key = 'deposit' AND position_title = 'Operations Manager';

  -- Ensure RO deposit = 10%
  UPDATE public.plan_cascade_rules
  SET cascade_percentage = 10.0, updated_at = now()
  WHERE plan_period = v_period AND branch_name = v_branch
    AND indicator_key = 'deposit' AND position_title = 'Relationship Officer';

  -- CSO deposit pool = 25% (this is the POOL rate, individual = pool ÷ CSO count)
  UPDATE public.plan_cascade_rules
  SET cascade_percentage = 25.0, cso_pool_percentage = 25.0, updated_at = now()
  WHERE plan_period = v_period AND branch_name = v_branch
    AND indicator_key = 'deposit' AND position_title = 'Customer Service Officer';

  RAISE NOTICE 'Deposit cascade rules verified: BM=30%%, BCSM=25%%, OM=10%%, RO=10%%, CSO Pool=25%%';
END $$;

-- ── 7. Fix any old 3% CSO deposit logic in cso_cascade_tracking ──────────────

UPDATE public.cso_cascade_tracking
SET
  original_cso_percentage = 25.0,
  status = 'active',
  updated_at = now()
WHERE indicator_key = 'deposit'
  AND (original_cso_percentage < 20 OR original_cso_percentage IS NULL);

-- ── 8. Normalize indicator names in uploaded_branch_plan_rows ────────────────
-- Ensure all deposit variants map to canonical 'deposit' key

UPDATE public.uploaded_branch_plan_rows
SET
  cascade_indicator_key = 'deposit',
  updated_at = now()
WHERE is_active = true
  AND LOWER(TRIM(indicator_name)) IN (
    'deposit', 'total deposit', 'total deposits',
    'deposit mobilization', 'deposit mobilisation',
    'resource mobilization', 'resource mobilisation',
    'deposit mobilization target', 'total deposit amount',
    'total deposit balance', 'total deposit target'
  )
  AND (cascade_indicator_key IS NULL OR cascade_indicator_key != 'deposit');

-- Normalize Customer Base / Account variants
UPDATE public.uploaded_branch_plan_rows
SET
  cascade_indicator_key = 'customer_base',
  updated_at = now()
WHERE is_active = true
  AND LOWER(TRIM(indicator_name)) IN (
    'customer base', 'customer base / account', 'account',
    'account opening', 'new account', 'new accounts'
  )
  AND (cascade_indicator_key IS NULL OR cascade_indicator_key NOT IN ('customer_base', 'accounts_birr_1000', 'new_accounts_birr_50'));

-- Normalize Digital variants
UPDATE public.uploaded_branch_plan_rows
SET
  cascade_indicator_key = 'digital_recruitment',
  updated_at = now()
WHERE is_active = true
  AND LOWER(TRIM(indicator_name)) IN (
    'digital', 'digital channel', 'digital banking',
    'digital channel performance', 'digital channel recruitment'
  )
  AND (cascade_indicator_key IS NULL OR cascade_indicator_key NOT LIKE 'digital%');

-- ── 9. Normalize indicator names in uploaded_cascade_rows ────────────────────

UPDATE public.uploaded_cascade_rows
SET
  indicator_key = 'deposit',
  updated_at = now()
WHERE is_active = true
  AND LOWER(TRIM(indicator_name)) IN (
    'deposit', 'total deposit', 'total deposits',
    'deposit mobilization', 'deposit mobilisation',
    'resource mobilization', 'resource mobilisation',
    'deposit mobilization target', 'total deposit amount',
    'total deposit balance', 'total deposit target'
  )
  AND (indicator_key IS NULL OR indicator_key != 'deposit');

-- ── 10. Normalize plan_cascade_rules indicator names ─────────────────────────

UPDATE public.plan_cascade_rules
SET
  indicator_key = 'deposit',
  indicator_name = 'Deposit',
  indicator_display_name = 'Deposit',
  updated_at = now()
WHERE plan_period = '2026/2027'
  AND LOWER(TRIM(indicator_name)) IN (
    'total deposit', 'total deposits', 'deposit mobilization',
    'deposit mobilisation', 'resource mobilization',
    'resource mobilisation', 'deposit mobilization target'
  );

-- ── DONE ─────────────────────────────────────────────────────────────────────
DO $$
BEGIN
  RAISE NOTICE 'Migration 20260902160000 complete:';
  RAISE NOTICE '  - indicator_cso_pool_rules table created and seeded';
  RAISE NOTICE '  - Deposit CSO pool = 25%%, Customer Base/Account = 40%%, Digital = 35%%';
  RAISE NOTICE '  - Deposit branch plan values verified (stored in thousands)';
  RAISE NOTICE '  - Indicator normalization applied to all plan tables';
END $$;
