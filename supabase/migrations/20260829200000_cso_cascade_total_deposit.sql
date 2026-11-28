-- ============================================================
-- CSO CASCADE FIX + TOTAL DEPOSIT INDICATOR
-- 1. CSO cascade % = former value ÷ 8 for all indicators
-- 2. Add Total Deposit = Conventional Retail + IFB Retail
--    as a single indicator in branch_plans
-- ============================================================

-- 1. Update CSO cascade percentages: new = former ÷ 8
-- Former values: deposit indicators = 25, accounts = 40, digital = 35, fcy/npl/loans = 0
-- New values: 25/8 ≈ 3.125, 40/8 = 5, 35/8 ≈ 4.375, 0/8 = 0

DO $$
DECLARE
    v_period TEXT := '2025-2026';
BEGIN

-- Retail Conventional: CSO was 25 → now 25/8 = 3.125
UPDATE public.plan_cascade_rules
SET cascade_percentage = 3.125, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'retail_conventional';

-- Retail IFB: CSO was 25 → now 3.125
UPDATE public.plan_cascade_rules
SET cascade_percentage = 3.125, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'retail_ifb';

-- Conv Retail <20M: CSO was 25 → now 3.125
UPDATE public.plan_cascade_rules
SET cascade_percentage = 3.125, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'conv_retail_lt20m';

-- IFB Retail <20M: CSO was 25 → now 3.125
UPDATE public.plan_cascade_rules
SET cascade_percentage = 3.125, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'ifb_retail_lt20m';

-- FCY Generated: CSO was 0 → stays 0
-- NPL Reduction: CSO was 0 → stays 0
-- Loans Special Mention: CSO was 0 → stays 0

-- Accounts >= Birr 1,000: CSO was 40 → now 40/8 = 5
UPDATE public.plan_cascade_rules
SET cascade_percentage = 5, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'accounts_birr_1000';

-- New Accounts >= Birr 50: CSO was 40 → now 5
UPDATE public.plan_cascade_rules
SET cascade_percentage = 5, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'new_accounts_birr_50';

-- Digital Recruitment: CSO was 35 → now 35/8 = 4.375
UPDATE public.plan_cascade_rules
SET cascade_percentage = 4.375, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'digital_recruitment';

-- Digital Activation: CSO was 35 → now 4.375
UPDATE public.plan_cascade_rules
SET cascade_percentage = 4.375, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'digital_activation';

-- Digital Transaction Volume: CSO was 35 → now 4.375
UPDATE public.plan_cascade_rules
SET cascade_percentage = 4.375, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'digital_txn_volume';

-- Digital Transaction Value: CSO was 35 → now 4.375
UPDATE public.plan_cascade_rules
SET cascade_percentage = 4.375, updated_at = now()
WHERE plan_period = v_period
  AND position_title = 'Customer Service Officer'
  AND indicator_key = 'digital_txn_value';

END $$;

-- 2. Add Total Deposit cascade rule (Conventional Retail + IFB Retail combined)
-- This is a virtual indicator computed in the app from existing data.
-- We add a cascade rule entry so it appears in the indicator dropdown.
-- Total Deposit cascade % = same as retail_conventional (since it's the sum)
-- BM=30, BCSM=25, OM=10, RO=10, CSO=3.125

DO $$
DECLARE
    v_period TEXT := '2025-2026';
BEGIN

INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'total_deposit', 'Total Deposit (Conventional Retail + IFB Retail)', 'Total Deposit (Conventional Retail + IFB Retail)', 'Branch Manager', 30, true),
    (v_period, 'total_deposit', 'Total Deposit (Conventional Retail + IFB Retail)', 'Total Deposit (Conventional Retail + IFB Retail)', 'Business & Customer Service Manager', 25, true),
    (v_period, 'total_deposit', 'Total Deposit (Conventional Retail + IFB Retail)', 'Total Deposit (Conventional Retail + IFB Retail)', 'Operations Manager', 10, true),
    (v_period, 'total_deposit', 'Total Deposit (Conventional Retail + IFB Retail)', 'Total Deposit (Conventional Retail + IFB Retail)', 'Relationship Officer', 10, true),
    (v_period, 'total_deposit', 'Total Deposit (Conventional Retail + IFB Retail)', 'Total Deposit (Conventional Retail + IFB Retail)', 'Customer Service Officer', 3.125, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

END $$;
