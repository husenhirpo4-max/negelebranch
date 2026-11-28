-- ============================================================
-- PLAN CASCADE RULES SEED + INDICATOR MAPPING
-- Seeds exact position cascade percentages from the attached
-- Branch Plan Cascading Guideline (Annex Ia).
-- Positions: BM | BCSM | OM | RO | CSO
-- ============================================================

-- 1. Add cascade_indicator_key to branch_plans for mapping
ALTER TABLE public.branch_plans
    ADD COLUMN IF NOT EXISTS cascade_indicator_key TEXT;

-- 2. Update existing branch_plans rows with their cascade_indicator_key
-- These keys link branch_plan rows to plan_cascade_rules.indicator_key
UPDATE public.branch_plans SET cascade_indicator_key = 'retail_conventional'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('Conventional Retail', 'Retail Deposit');

UPDATE public.branch_plans SET cascade_indicator_key = 'retail_ifb'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('IFB Retail', 'IFB Deposit');

UPDATE public.branch_plans SET cascade_indicator_key = 'conv_retail_lt20m'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('Conv Retail <20 mill', 'Retail Deposit <20 mill');

UPDATE public.branch_plans SET cascade_indicator_key = 'ifb_retail_lt20m'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name = 'IFB Retail <20 mill';

UPDATE public.branch_plans SET cascade_indicator_key = 'fcy_generated'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('SWIFT', 'Remittance', 'From Digital Channel');

UPDATE public.branch_plans SET cascade_indicator_key = 'npl_reduction'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name = 'NPL Ratio (%)';

UPDATE public.branch_plans SET cascade_indicator_key = 'loans_special_mention'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('Aggregate Loans & Advances', 'Conventional Loan', 'IFB Financing');

UPDATE public.branch_plans SET cascade_indicator_key = 'accounts_birr_1000'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name = 'Existing Account Min Deposit Birr 1000';

UPDATE public.branch_plans SET cascade_indicator_key = 'new_accounts_birr_50'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name = 'New Account Min Deposit Birr 50';

UPDATE public.branch_plans SET cascade_indicator_key = 'digital_recruitment'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN (
    'ATM Card Issuance', 'Mobile Banking', 'Internet Banking',
    'Agent', 'POS Terminal', 'Merchant Biller', 'School'
  );

UPDATE public.branch_plans SET cascade_indicator_key = 'digital_activation'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN (
    'Active ATM Card', 'Active Mobile Banking Users', 'Active Internet Banking Users',
    'Active Agent', 'Active POS', 'Active Merchant/Billers', 'Active Schools'
  );

UPDATE public.branch_plans SET cascade_indicator_key = 'digital_txn_volume'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('Total Digital Transaction Volume', 'DC % Volume');

UPDATE public.branch_plans SET cascade_indicator_key = 'digital_txn_value'
WHERE branch_name = 'Arsi Negele Branch'
  AND indicator_name IN ('Total Digital Transaction Value', 'DC % Value');

-- 3. Add display_name and indicator_key columns to plan_cascade_rules
ALTER TABLE public.plan_cascade_rules
    ADD COLUMN IF NOT EXISTS indicator_key TEXT,
    ADD COLUMN IF NOT EXISTS indicator_display_name TEXT;

-- 4. Drop old unique index and recreate with indicator_key
DROP INDEX IF EXISTS idx_plan_cascade_rules_unique;
CREATE UNIQUE INDEX IF NOT EXISTS idx_plan_cascade_rules_unique_key
    ON public.plan_cascade_rules (plan_period, indicator_key, position_title);

-- 5. SEED CASCADE RULES
-- Positions: BM=Branch Manager, BCSM=Business & Customer Service Manager,
--            OM=Operations Manager, RO=Relationship Officer, CSO=Customer Service Officer
-- Percentages from Annex Ia exactly as provided.

DO $$
DECLARE
    v_period TEXT := '2025-2026';
BEGIN

-- ── 1.1 Retail Conventional (30/25/10/10/25) ────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'retail_conventional', 'Incremental Total Deposit from Retail Conventional', 'Incremental Total Deposit from Retail Conventional', 'Branch Manager', 30, true),
    (v_period, 'retail_conventional', 'Incremental Total Deposit from Retail Conventional', 'Incremental Total Deposit from Retail Conventional', 'Business & Customer Service Manager', 25, true),
    (v_period, 'retail_conventional', 'Incremental Total Deposit from Retail Conventional', 'Incremental Total Deposit from Retail Conventional', 'Operations Manager', 10, true),
    (v_period, 'retail_conventional', 'Incremental Total Deposit from Retail Conventional', 'Incremental Total Deposit from Retail Conventional', 'Relationship Officer', 10, true),
    (v_period, 'retail_conventional', 'Incremental Total Deposit from Retail Conventional', 'Incremental Total Deposit from Retail Conventional', 'Customer Service Officer', 25, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── 1.2 Retail IFB (30/25/10/10/25) ─────────────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'retail_ifb', 'Incremental Total Deposit from Retail IFB', 'Incremental Total Deposit from Retail IFB', 'Branch Manager', 30, true),
    (v_period, 'retail_ifb', 'Incremental Total Deposit from Retail IFB', 'Incremental Total Deposit from Retail IFB', 'Business & Customer Service Manager', 25, true),
    (v_period, 'retail_ifb', 'Incremental Total Deposit from Retail IFB', 'Incremental Total Deposit from Retail IFB', 'Operations Manager', 10, true),
    (v_period, 'retail_ifb', 'Incremental Total Deposit from Retail IFB', 'Incremental Total Deposit from Retail IFB', 'Relationship Officer', 10, true),
    (v_period, 'retail_ifb', 'Incremental Total Deposit from Retail IFB', 'Incremental Total Deposit from Retail IFB', 'Customer Service Officer', 25, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── 1.3 Conventional Retail <20M (30/25/10/10/25) ───────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'conv_retail_lt20m', 'Incremental Conventional Retail Deposit Growth <20M', 'Incremental Conventional Retail Deposit Growth <20M', 'Branch Manager', 30, true),
    (v_period, 'conv_retail_lt20m', 'Incremental Conventional Retail Deposit Growth <20M', 'Incremental Conventional Retail Deposit Growth <20M', 'Business & Customer Service Manager', 25, true),
    (v_period, 'conv_retail_lt20m', 'Incremental Conventional Retail Deposit Growth <20M', 'Incremental Conventional Retail Deposit Growth <20M', 'Operations Manager', 10, true),
    (v_period, 'conv_retail_lt20m', 'Incremental Conventional Retail Deposit Growth <20M', 'Incremental Conventional Retail Deposit Growth <20M', 'Relationship Officer', 10, true),
    (v_period, 'conv_retail_lt20m', 'Incremental Conventional Retail Deposit Growth <20M', 'Incremental Conventional Retail Deposit Growth <20M', 'Customer Service Officer', 25, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── 1.4 IFB Retail <20M (30/25/10/10/25) ────────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'ifb_retail_lt20m', 'Incremental IFB Retail Deposit Growth <20M', 'Incremental IFB Retail Deposit Growth <20M', 'Branch Manager', 30, true),
    (v_period, 'ifb_retail_lt20m', 'Incremental IFB Retail Deposit Growth <20M', 'Incremental IFB Retail Deposit Growth <20M', 'Business & Customer Service Manager', 25, true),
    (v_period, 'ifb_retail_lt20m', 'Incremental IFB Retail Deposit Growth <20M', 'Incremental IFB Retail Deposit Growth <20M', 'Operations Manager', 10, true),
    (v_period, 'ifb_retail_lt20m', 'Incremental IFB Retail Deposit Growth <20M', 'Incremental IFB Retail Deposit Growth <20M', 'Relationship Officer', 10, true),
    (v_period, 'ifb_retail_lt20m', 'Incremental IFB Retail Deposit Growth <20M', 'Incremental IFB Retail Deposit Growth <20M', 'Customer Service Officer', 25, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── 2.1 FCY Generated (80/5/5/10/0) ─────────────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'fcy_generated', 'FCY Generated', 'FCY Generated', 'Branch Manager', 80, true),
    (v_period, 'fcy_generated', 'FCY Generated', 'FCY Generated', 'Business & Customer Service Manager', 5, true),
    (v_period, 'fcy_generated', 'FCY Generated', 'FCY Generated', 'Operations Manager', 5, true),
    (v_period, 'fcy_generated', 'FCY Generated', 'FCY Generated', 'Relationship Officer', 10, true),
    (v_period, 'fcy_generated', 'FCY Generated', 'FCY Generated', 'Customer Service Officer', 0, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── 3.1 NPL Reduction (80/0/0/20/0) ─────────────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'npl_reduction', 'NPL Reduction (maximum 2%)', 'NPL Reduction (maximum 2%)', 'Branch Manager', 80, true),
    (v_period, 'npl_reduction', 'NPL Reduction (maximum 2%)', 'NPL Reduction (maximum 2%)', 'Business & Customer Service Manager', 0, true),
    (v_period, 'npl_reduction', 'NPL Reduction (maximum 2%)', 'NPL Reduction (maximum 2%)', 'Operations Manager', 0, true),
    (v_period, 'npl_reduction', 'NPL Reduction (maximum 2%)', 'NPL Reduction (maximum 2%)', 'Relationship Officer', 20, true),
    (v_period, 'npl_reduction', 'NPL Reduction (maximum 2%)', 'NPL Reduction (maximum 2%)', 'Customer Service Officer', 0, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── 3.2 Loans under Special Mention (70/0/0/30/0) ───────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'loans_special_mention', 'Loans under Special Mention (Maximum Ratio 3%)', 'Loans under Special Mention (Maximum Ratio 3%)', 'Branch Manager', 70, true),
    (v_period, 'loans_special_mention', 'Loans under Special Mention (Maximum Ratio 3%)', 'Loans under Special Mention (Maximum Ratio 3%)', 'Business & Customer Service Manager', 0, true),
    (v_period, 'loans_special_mention', 'Loans under Special Mention (Maximum Ratio 3%)', 'Loans under Special Mention (Maximum Ratio 3%)', 'Operations Manager', 0, true),
    (v_period, 'loans_special_mention', 'Loans under Special Mention (Maximum Ratio 3%)', 'Loans under Special Mention (Maximum Ratio 3%)', 'Relationship Officer', 30, true),
    (v_period, 'loans_special_mention', 'Loans under Special Mention (Maximum Ratio 3%)', 'Loans under Special Mention (Maximum Ratio 3%)', 'Customer Service Officer', 0, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── IV.1 Accounts >= Birr 1,000 (10/20/15/15/40) ────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'accounts_birr_1000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Branch Manager', 10, true),
    (v_period, 'accounts_birr_1000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Business & Customer Service Manager', 20, true),
    (v_period, 'accounts_birr_1000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Operations Manager', 15, true),
    (v_period, 'accounts_birr_1000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Relationship Officer', 15, true),
    (v_period, 'accounts_birr_1000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Growth in Number of Accounts with Balance >= Birr 1,000', 'Customer Service Officer', 40, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── IV.2 New Accounts >= Birr 50 (10/20/15/15/40) ───────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'new_accounts_birr_50', 'New Accounts with Minimum Deposit of Birr 50', 'New Accounts with Minimum Deposit of Birr 50', 'Branch Manager', 10, true),
    (v_period, 'new_accounts_birr_50', 'New Accounts with Minimum Deposit of Birr 50', 'New Accounts with Minimum Deposit of Birr 50', 'Business & Customer Service Manager', 20, true),
    (v_period, 'new_accounts_birr_50', 'New Accounts with Minimum Deposit of Birr 50', 'New Accounts with Minimum Deposit of Birr 50', 'Operations Manager', 15, true),
    (v_period, 'new_accounts_birr_50', 'New Accounts with Minimum Deposit of Birr 50', 'New Accounts with Minimum Deposit of Birr 50', 'Relationship Officer', 15, true),
    (v_period, 'new_accounts_birr_50', 'New Accounts with Minimum Deposit of Birr 50', 'New Accounts with Minimum Deposit of Birr 50', 'Customer Service Officer', 40, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── V.1 Digital Recruitment (10/25/15/15/35) ────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'digital_recruitment', 'Incremental Digital Channel Recruitment Performance', 'Incremental Digital Channel Recruitment Performance', 'Branch Manager', 10, true),
    (v_period, 'digital_recruitment', 'Incremental Digital Channel Recruitment Performance', 'Incremental Digital Channel Recruitment Performance', 'Business & Customer Service Manager', 25, true),
    (v_period, 'digital_recruitment', 'Incremental Digital Channel Recruitment Performance', 'Incremental Digital Channel Recruitment Performance', 'Operations Manager', 15, true),
    (v_period, 'digital_recruitment', 'Incremental Digital Channel Recruitment Performance', 'Incremental Digital Channel Recruitment Performance', 'Relationship Officer', 15, true),
    (v_period, 'digital_recruitment', 'Incremental Digital Channel Recruitment Performance', 'Incremental Digital Channel Recruitment Performance', 'Customer Service Officer', 35, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── V.2 Digital Activation (10/15/25/15/35) ─────────────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'digital_activation', 'Incremental Digital Channel Activation Performance', 'Incremental Digital Channel Activation Performance', 'Branch Manager', 10, true),
    (v_period, 'digital_activation', 'Incremental Digital Channel Activation Performance', 'Incremental Digital Channel Activation Performance', 'Business & Customer Service Manager', 15, true),
    (v_period, 'digital_activation', 'Incremental Digital Channel Activation Performance', 'Incremental Digital Channel Activation Performance', 'Operations Manager', 25, true),
    (v_period, 'digital_activation', 'Incremental Digital Channel Activation Performance', 'Incremental Digital Channel Activation Performance', 'Relationship Officer', 15, true),
    (v_period, 'digital_activation', 'Incremental Digital Channel Activation Performance', 'Incremental Digital Channel Activation Performance', 'Customer Service Officer', 35, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── V.3 Digital Transaction Volume (10/15/25/15/35) ─────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'digital_txn_volume', 'Incremental Digital Channel Transaction Volume Growth', 'Incremental Digital Channel Transaction Volume Growth', 'Branch Manager', 10, true),
    (v_period, 'digital_txn_volume', 'Incremental Digital Channel Transaction Volume Growth', 'Incremental Digital Channel Transaction Volume Growth', 'Business & Customer Service Manager', 15, true),
    (v_period, 'digital_txn_volume', 'Incremental Digital Channel Transaction Volume Growth', 'Incremental Digital Channel Transaction Volume Growth', 'Operations Manager', 25, true),
    (v_period, 'digital_txn_volume', 'Incremental Digital Channel Transaction Volume Growth', 'Incremental Digital Channel Transaction Volume Growth', 'Relationship Officer', 15, true),
    (v_period, 'digital_txn_volume', 'Incremental Digital Channel Transaction Volume Growth', 'Incremental Digital Channel Transaction Volume Growth', 'Customer Service Officer', 35, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

-- ── V.4 Digital Transaction Value (10/15/25/15/35) ──────────────────────────
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period, 'digital_txn_value', 'Incremental Digital Channel Transaction Value Growth', 'Incremental Digital Channel Transaction Value Growth', 'Branch Manager', 10, true),
    (v_period, 'digital_txn_value', 'Incremental Digital Channel Transaction Value Growth', 'Incremental Digital Channel Transaction Value Growth', 'Business & Customer Service Manager', 15, true),
    (v_period, 'digital_txn_value', 'Incremental Digital Channel Transaction Value Growth', 'Incremental Digital Channel Transaction Value Growth', 'Operations Manager', 25, true),
    (v_period, 'digital_txn_value', 'Incremental Digital Channel Transaction Value Growth', 'Incremental Digital Channel Transaction Value Growth', 'Relationship Officer', 15, true),
    (v_period, 'digital_txn_value', 'Incremental Digital Channel Transaction Value Growth', 'Incremental Digital Channel Transaction Value Growth', 'Customer Service Officer', 35, true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Cascade rules seed failed: %', SQLERRM;
END $$;

-- 6. Create a view for easy individual plan calculation
-- individual_monthly_plan = branch_plan_month_value * (cascade_percentage / 100)
CREATE OR REPLACE VIEW public.v_individual_plan AS
SELECT
    bp.id AS plan_id,
    bp.branch_name,
    bp.plan_period,
    bp.indicator_name,
    bp.indicator_category,
    bp.indicator_order,
    bp.cascade_indicator_key,
    bp.is_percentage,
    bp.july_value,
    bp.august_value,
    bp.september_value,
    bp.october_value,
    bp.november_value,
    bp.december_value,
    bp.january_value,
    bp.february_value,
    bp.march_value,
    bp.april_value,
    bp.may_value,
    bp.june_value,
    pcr.indicator_key,
    pcr.indicator_display_name AS cascade_indicator_display,
    pcr.position_title,
    pcr.cascade_percentage,
    -- Pre-computed individual monthly values
    ROUND(COALESCE(bp.july_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_july,
    ROUND(COALESCE(bp.august_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_august,
    ROUND(COALESCE(bp.september_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_september,
    ROUND(COALESCE(bp.october_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_october,
    ROUND(COALESCE(bp.november_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_november,
    ROUND(COALESCE(bp.december_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_december,
    ROUND(COALESCE(bp.january_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_january,
    ROUND(COALESCE(bp.february_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_february,
    ROUND(COALESCE(bp.march_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_march,
    ROUND(COALESCE(bp.april_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_april,
    ROUND(COALESCE(bp.may_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_may,
    ROUND(COALESCE(bp.june_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_june
FROM public.branch_plans bp
JOIN public.plan_cascade_rules pcr
    ON bp.cascade_indicator_key = pcr.indicator_key
    AND bp.plan_period = pcr.plan_period
    AND pcr.is_active = true
WHERE bp.branch_name = 'Arsi Negele Branch';

-- 7. RLS on the view (inherits from base tables, but grant select)
GRANT SELECT ON public.v_individual_plan TO public;

-- 8. Position normalization helper function
-- Maps staff_users.position values to cascade rule position_title values
CREATE OR REPLACE FUNCTION public.normalize_position_for_cascade(raw_position TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
SELECT CASE
    WHEN raw_position ILIKE '%branch manager%' OR raw_position ILIKE 'BM' THEN 'Branch Manager'
    WHEN raw_position ILIKE '%business%customer%' OR raw_position ILIKE 'BCSM' OR raw_position ILIKE '%customer service manager%' THEN 'Business & Customer Service Manager'
    WHEN raw_position ILIKE '%operations manager%' OR raw_position ILIKE 'OM' THEN 'Operations Manager'
    WHEN raw_position ILIKE '%relationship officer%' OR raw_position ILIKE 'RO' THEN 'Relationship Officer'
    WHEN raw_position ILIKE '%customer service officer%' OR raw_position ILIKE 'CSO' THEN 'Customer Service Officer'
    ELSE raw_position
END
$$;
