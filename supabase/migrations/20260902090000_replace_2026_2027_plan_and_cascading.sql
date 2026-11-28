-- ============================================================
-- FULL REPLACEMENT: 2026/2027 BRANCH PLAN & CASCADING MATRIX
-- Arsi Negele Branch — Awash Bank
-- ============================================================
-- STEP 1: DELETE ALL OLD ACTIVE PLAN DATA (2025-2026)
-- STEP 2: SEED NEW 2026/2027 BRANCH TARGETS (July–June)
-- STEP 3: SEED NEW POSITION CASCADING MATRIX (BM/BCSM/OM/RO/CSO)
-- ============================================================

-- ── STEP 1: REMOVE OLD PLAN DATA ────────────────────────────────────────────

DO $$
BEGIN
  -- Delete old monthly overrides for 2025-2026
  DELETE FROM public.monthly_overrides
  WHERE plan_period = '2025-2026';

  -- Delete old branch BBF data for 2025-2026
  DELETE FROM public.branch_bbf
  WHERE plan_period = '2025-2026';

  -- Delete old cascade rules for 2025-2026
  DELETE FROM public.plan_cascade_rules
  WHERE plan_period = '2025-2026';

  -- Delete old branch plans for 2025-2026
  DELETE FROM public.branch_plans
  WHERE plan_period = '2025-2026';

  -- Also remove any uploaded plan rows tied to 2025-2026
  DELETE FROM public.uploaded_branch_plan_rows
  WHERE plan_period = '2025-2026';

  DELETE FROM public.uploaded_cascade_rows
  WHERE plan_period = '2025-2026';

  -- Remove individual plan snapshots for old period
  DELETE FROM public.individual_plan_snapshots
  WHERE plan_period = '2025-2026';

  RAISE NOTICE 'Old 2025-2026 plan and cascading data deleted.';
END $$;

-- ── STEP 2: ADD fiscal_year column to branch_plans if not present ────────────

ALTER TABLE public.branch_plans
  ADD COLUMN IF NOT EXISTS fiscal_year TEXT DEFAULT '2026/2027';

ALTER TABLE public.plan_cascade_rules
  ADD COLUMN IF NOT EXISTS fiscal_year TEXT DEFAULT '2026/2027';

-- ── STEP 3: SEED NEW 2026/2027 BRANCH TARGETS ───────────────────────────────
-- Values are stored in their natural units as given in the specification.
-- Financial values (Deposit, Loans, FCY, etc.) are in thousands (ETB × 1000).
-- The application multiplies by 1000 when displaying (_isFinancialIndicator check).
-- Count/Volume indicators are stored as-is.

DO $$
DECLARE
  v_branch TEXT := 'Arsi Negele Branch';
  v_period TEXT := '2026/2027';
BEGIN

-- ── DEPOSIT ──────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Deposit', 'Deposit', 1,
   8431.08, 20234.60, 35410.55, 50586.49, 66605.55, 82624.61,
   96114.34, 109604.07, 123093.80, 138269.75, 153445.70, 168621.65,
   false, 'deposit')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── LOANS ─────────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Loans', 'Loan', 2,
   4333.41, 10400.18, 18200.32, 26000.45, 34233.93, 42467.41,
   49400.86, 56334.32, 63267.77, 71067.91, 78868.04, 86668.18,
   false, 'loans')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── NPL RATIO ─────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'NPL Ratio (%)', 'Loan', 3,
   2, 2, 2, 2, 2, 2,
   2, 2, 2, 2, 2, 2,
   true, 'npl_ratio')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── CUSTOMER BASE ─────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Customer Base', 'Digital', 4,
   339.68, 679.36, 1061.50, 1401.18, 1740.86, 2123.00,
   2462.68, 2802.36, 3184.50, 3524.18, 3863.86, 4246.00,
   false, 'customer_base')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ATM CARD ISSUANCE ─────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'ATM Card Issuance', 'Digital', 5,
   87.92, 175.84, 274.75, 362.67, 450.59, 549.50,
   637.42, 725.34, 824.25, 912.17, 1000.09, 1099.00,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── MOBILE BANKING ────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Mobile Banking', 'Digital', 6,
   232.36, 464.72, 726.13, 958.49, 1190.85, 1452.26,
   1684.62, 1916.98, 2178.39, 2410.75, 2643.11, 2904.51,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── INTERNET BANKING ──────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Internet Banking', 'Digital', 7,
   0, 1.00, 1.00, 1.00, 1.00, 1.00,
   1.00, 2.00, 2.00, 2.00, 2.00, 2.00,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── AGENT ─────────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Agent', 'Digital', 8,
   7.00, 7.00, 7.00, 7.00, 7.00, 7.00,
   7.00, 7.00, 7.00, 7.00, 7.00, 7.00,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── POS TERMINAL ──────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'POS Terminal', 'Digital', 9,
   0, 0, 0, 1.00, 2.00, 3.00,
   4.00, 5.00, 6.00, 8.00, 8.00, 8.00,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── MERCHANT BILLER ───────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Merchant Biller', 'Digital', 10,
   48.00, 96.00, 150.00, 198.00, 246.00, 300.00,
   348.00, 396.00, 450.00, 498.00, 546.00, 600.00,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── SCHOOL ────────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'School', 'Digital', 11,
   0, 1.00, 1.00, 1.00, 1.00, 2.00,
   2.00, 2.00, 2.00, 2.00, 3.00, 3.00,
   false, 'digital_recruitment')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── MINIMUM BIRR 1000 ─────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Minimum of Birr 1000', 'Account', 12,
   253.93, 507.87, 793.54, 1047.48, 1301.41, 1587.09,
   1841.02, 2094.95, 2380.63, 2634.56, 2888.50, 3174.17,
   false, 'accounts_birr_1000')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── MINIMUM BIRR 50 ───────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Minimum of Birr 50', 'Account', 13,
   323.71, 647.42, 1011.59, 1335.30, 1659.01, 2023.18,
   2346.89, 2670.59, 3034.77, 3358.48, 3682.18, 4046.36,
   false, 'new_accounts_birr_50')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── INACTIVE ACCOUNTS ─────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Inactive Accounts', 'Account', 14,
   399.90, 799.80, 1249.68, 1649.58, 2049.48, 2499.37,
   2899.26, 3299.16, 3749.05, 4148.95, 4548.85, 4998.73,
   false, NULL)
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  updated_at = now();

-- ── ZERO BALANCE ACCOUNTS ─────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Zero Balance Accounts', 'Account', 15,
   89.05, 178.09, 278.27, 367.32, 456.36, 556.54,
   645.58, 734.63, 834.81, 923.85, 1012.90, 1113.08,
   false, NULL)
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  updated_at = now();

-- ── ACTIVE ATM CARD ───────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active ATM Card', 'Digital', 16,
   69.96, 139.92, 218.63, 288.59, 358.56, 437.26,
   507.23, 577.19, 655.90, 725.86, 795.82, 874.53,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ACTIVE MB USERS ───────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active MB Users', 'Digital', 17,
   161.17, 322.34, 503.66, 664.83, 826.01, 1007.32,
   1168.50, 1329.67, 1510.99, 1672.16, 1833.33, 2014.65,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ACTIVE IB ─────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active IB', 'Digital', 18,
   0, 0, 1.00, 1.00, 1.00, 1.00,
   1.00, 1.00, 1.00, 1.00, 1.00, 1.00,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ACTIVE AGENT ──────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active Agent', 'Digital', 19,
   1.00, 1.00, 2.00, 2.00, 3.00, 3.00,
   4.00, 5.00, 5.00, 5.00, 5.00, 6.00,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ACTIVE POS ────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active POS', 'Digital', 20,
   0, 0, 0, 1.00, 2.00, 3.00,
   4.00, 5.00, 6.00, 7.00, 7.00, 7.00,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ACTIVE MERCHANT/BILLERS ───────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active Merchant/Billers', 'Digital', 21,
   43.89, 87.78, 137.15, 181.04, 224.93, 274.30,
   318.19, 362.08, 411.45, 455.34, 499.23, 548.60,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── ACTIVE SCHOOLS ────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active Schools', 'Digital', 22,
   1.00, 1.00, 1.00, 1.00, 1.00, 2.00,
   2.00, 2.00, 2.00, 2.00, 2.00, 2.00,
   false, 'digital_activation')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── TOTAL DIGITAL TRANSACTION VALUE ──────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Total Digital Transaction Value', 'Digital', 23,
   634.70, 1269.40, 1983.44, 2618.15, 3252.85, 3966.89,
   4601.59, 5236.29, 5950.33, 6585.04, 7219.74, 7933.78,
   false, 'digital_txn_value')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── DC % VALUE ────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'DC % Value', 'Digital', 24,
   0.78, 0.78, 0.78, 0.79, 0.79, 0.79,
   0.79, 0.80, 0.80, 0.80, 0.81, 0.81,
   true, NULL)
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  updated_at = now();

-- ── TOTAL DIGITAL TRANSACTION VOLUME ─────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Total Digital Transaction Volume', 'Digital', 25,
   85720.39, 171440.78, 267876.23, 353596.62, 439317.01, 535752.45,
   621472.84, 707193.24, 803628.68, 889349.07, 975069.46, 1071504.90,
   false, 'digital_txn_volume')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── DC % VOLUME ───────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'DC % Volume', 'Digital', 26,
   0.87, 0.87, 0.88, 0.88, 0.89, 0.89,
   0.90, 0.90, 0.91, 0.91, 0.92, 0.92,
   true, NULL)
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  updated_at = now();

-- ── FOREIGN CURRENCY ──────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Foreign Currency', 'FCY', 27,
   37.10, 77.87, 104.62, 135.34, 161.30, 188.16,
   213.20, 241.69, 280.29, 314.84, 350.12, 381.97,
   false, 'fcy_generated')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── SWIFT ─────────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'SWIFT', 'FCY', 28,
   33.27, 70.85, 95.50, 122.89, 145.90, 170.66,
   193.73, 219.99, 255.57, 287.41, 319.92, 349.01,
   false, 'fcy_generated')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── REMITTANCE ────────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Remittance', 'FCY', 29,
   2.83, 6.02, 8.12, 10.45, 12.40, 14.51,
   16.47, 18.70, 21.72, 24.43, 27.19, 29.67,
   false, 'fcy_generated')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  cascade_indicator_key = EXCLUDED.cascade_indicator_key,
  updated_at = now();

-- ── FROM DIGITAL CHANNEL ──────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'From Digital Channel', 'FCY', 30,
   1.00, 1.00, 1.00, 2.00, 3.00, 3.00,
   3.00, 3.00, 3.00, 3.00, 3.00, 3.29,
   false, NULL)
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  updated_at = now();

-- ── NON-DIGITAL ───────────────────────────────────────────────────────────────

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Non-Digital', 'FCY', 31,
   34.27, 71.85, 96.50, 124.89, 148.90, 173.66,
   196.73, 222.99, 258.57, 290.41, 322.92, 352.30,
   false, NULL)
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  july_value = EXCLUDED.july_value, august_value = EXCLUDED.august_value,
  september_value = EXCLUDED.september_value, october_value = EXCLUDED.october_value,
  november_value = EXCLUDED.november_value, december_value = EXCLUDED.december_value,
  january_value = EXCLUDED.january_value, february_value = EXCLUDED.february_value,
  march_value = EXCLUDED.march_value, april_value = EXCLUDED.april_value,
  may_value = EXCLUDED.may_value, june_value = EXCLUDED.june_value,
  updated_at = now();

  RAISE NOTICE '2026/2027 branch plan data seeded for Arsi Negele Branch.';
END $$;

-- ── STEP 4: SEED NEW POSITION CASCADING MATRIX ──────────────────────────────
-- Positions: BM | BCSM | OM | RO | CSO
-- Percentages exactly as specified in the 2026/2027 cascading matrix.

DO $$
DECLARE
  v_period TEXT := '2026/2027';
  v_branch TEXT := 'Arsi Negele Branch';
BEGIN

-- ── DEPOSIT (BM=30, BCSM=25, OM=10, RO=10, CSO=25) ──────────────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'deposit', 'Deposit', 'Deposit', 'Branch Manager', 30, true, v_branch),
  (v_period, v_period, 'deposit', 'Deposit', 'Deposit', 'Business & Customer Service Manager', 25, true, v_branch),
  (v_period, v_period, 'deposit', 'Deposit', 'Deposit', 'Operations Manager', 10, true, v_branch),
  (v_period, v_period, 'deposit', 'Deposit', 'Deposit', 'Relationship Officer', 10, true, v_branch),
  (v_period, v_period, 'deposit', 'Deposit', 'Deposit', 'Customer Service Officer', 25, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── FCY (BM=80, BCSM=5, OM=5, RO=10, CSO=0) ─────────────────────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'fcy_generated', 'Foreign Currency (FCY)', 'Foreign Currency', 'Branch Manager', 80, true, v_branch),
  (v_period, v_period, 'fcy_generated', 'Foreign Currency (FCY)', 'Foreign Currency', 'Business & Customer Service Manager', 5, true, v_branch),
  (v_period, v_period, 'fcy_generated', 'Foreign Currency (FCY)', 'Foreign Currency', 'Operations Manager', 5, true, v_branch),
  (v_period, v_period, 'fcy_generated', 'Foreign Currency (FCY)', 'Foreign Currency', 'Relationship Officer', 10, true, v_branch),
  (v_period, v_period, 'fcy_generated', 'Foreign Currency (FCY)', 'Foreign Currency', 'Customer Service Officer', 0, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── NPL RATIO (BM=80, BCSM=0, OM=0, RO=20, CSO=0) ───────────────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'npl_ratio', 'NPL Ratio (%)', 'NPL Ratio (%)', 'Branch Manager', 80, true, v_branch),
  (v_period, v_period, 'npl_ratio', 'NPL Ratio (%)', 'NPL Ratio (%)', 'Business & Customer Service Manager', 0, true, v_branch),
  (v_period, v_period, 'npl_ratio', 'NPL Ratio (%)', 'NPL Ratio (%)', 'Operations Manager', 0, true, v_branch),
  (v_period, v_period, 'npl_ratio', 'NPL Ratio (%)', 'NPL Ratio (%)', 'Relationship Officer', 20, true, v_branch),
  (v_period, v_period, 'npl_ratio', 'NPL Ratio (%)', 'NPL Ratio (%)', 'Customer Service Officer', 0, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── SPM RATIO (BM=70, BCSM=0, OM=0, RO=30, CSO=0) ───────────────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'spm_ratio', 'Loans Under Special Mention (SPM Ratio)', 'Loans', 'Branch Manager', 70, true, v_branch),
  (v_period, v_period, 'spm_ratio', 'Loans Under Special Mention (SPM Ratio)', 'Loans', 'Business & Customer Service Manager', 0, true, v_branch),
  (v_period, v_period, 'spm_ratio', 'Loans Under Special Mention (SPM Ratio)', 'Loans', 'Operations Manager', 0, true, v_branch),
  (v_period, v_period, 'spm_ratio', 'Loans Under Special Mention (SPM Ratio)', 'Loans', 'Relationship Officer', 30, true, v_branch),
  (v_period, v_period, 'spm_ratio', 'Loans Under Special Mention (SPM Ratio)', 'Loans', 'Customer Service Officer', 0, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── MINIMUM BIRR 1000 (BM=10, BCSM=20, OM=15, RO=15, CSO=40) ────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'accounts_birr_1000', 'Minimum of Birr 1000 Accounts', 'Minimum of Birr 1000', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'accounts_birr_1000', 'Minimum of Birr 1000 Accounts', 'Minimum of Birr 1000', 'Business & Customer Service Manager', 20, true, v_branch),
  (v_period, v_period, 'accounts_birr_1000', 'Minimum of Birr 1000 Accounts', 'Minimum of Birr 1000', 'Operations Manager', 15, true, v_branch),
  (v_period, v_period, 'accounts_birr_1000', 'Minimum of Birr 1000 Accounts', 'Minimum of Birr 1000', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'accounts_birr_1000', 'Minimum of Birr 1000 Accounts', 'Minimum of Birr 1000', 'Customer Service Officer', 40, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── MINIMUM BIRR 50 (BM=10, BCSM=20, OM=15, RO=15, CSO=40) ──────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'new_accounts_birr_50', 'Minimum of Birr 50 Accounts', 'Minimum of Birr 50', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'new_accounts_birr_50', 'Minimum of Birr 50 Accounts', 'Minimum of Birr 50', 'Business & Customer Service Manager', 20, true, v_branch),
  (v_period, v_period, 'new_accounts_birr_50', 'Minimum of Birr 50 Accounts', 'Minimum of Birr 50', 'Operations Manager', 15, true, v_branch),
  (v_period, v_period, 'new_accounts_birr_50', 'Minimum of Birr 50 Accounts', 'Minimum of Birr 50', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'new_accounts_birr_50', 'Minimum of Birr 50 Accounts', 'Minimum of Birr 50', 'Customer Service Officer', 40, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── DIGITAL RECRUITMENT (BM=10, BCSM=25, OM=15, RO=15, CSO=35) ──────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'digital_recruitment', 'Digital Channel Recruitment', 'ATM Card Issuance', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'digital_recruitment', 'Digital Channel Recruitment', 'ATM Card Issuance', 'Business & Customer Service Manager', 25, true, v_branch),
  (v_period, v_period, 'digital_recruitment', 'Digital Channel Recruitment', 'ATM Card Issuance', 'Operations Manager', 15, true, v_branch),
  (v_period, v_period, 'digital_recruitment', 'Digital Channel Recruitment', 'ATM Card Issuance', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'digital_recruitment', 'Digital Channel Recruitment', 'ATM Card Issuance', 'Customer Service Officer', 35, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── DIGITAL ACTIVATION (BM=10, BCSM=15, OM=25, RO=15, CSO=35) ───────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'digital_activation', 'Digital Channel Activation', 'Active ATM Card', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'digital_activation', 'Digital Channel Activation', 'Active ATM Card', 'Business & Customer Service Manager', 15, true, v_branch),
  (v_period, v_period, 'digital_activation', 'Digital Channel Activation', 'Active ATM Card', 'Operations Manager', 25, true, v_branch),
  (v_period, v_period, 'digital_activation', 'Digital Channel Activation', 'Active ATM Card', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'digital_activation', 'Digital Channel Activation', 'Active ATM Card', 'Customer Service Officer', 35, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

-- ── DIGITAL TRANSACTION (BM=10, BCSM=15, OM=25, RO=15, CSO=35) ──────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Business & Customer Service Manager', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Operations Manager', 25, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Customer Service Officer', 35, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Business & Customer Service Manager', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Operations Manager', 25, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Customer Service Officer', 35, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
  fiscal_year = EXCLUDED.fiscal_year,
  cascade_percentage = EXCLUDED.cascade_percentage,
  indicator_display_name = EXCLUDED.indicator_display_name,
  branch_name = EXCLUDED.branch_name,
  is_active = true,
  updated_at = now();

  RAISE NOTICE '2026/2027 position cascading matrix seeded for Arsi Negele Branch.';
END $$;

-- ── STEP 5: UPDATE UNIQUE INDEX for plan_cascade_rules if needed ─────────────
-- The existing unique index is on (plan_period, indicator_key, position_title)
-- This is sufficient for the new data. No changes needed.

-- ── STEP 6: ENSURE branch_plans unique index covers new period ───────────────
-- Existing: idx_branch_plans_unique ON (branch_name, plan_period, indicator_name)
-- This covers the new 2026/2027 period automatically.

-- ── DONE ─────────────────────────────────────────────────────────────────────
DO $$
BEGIN
  RAISE NOTICE 'Migration 20260902090000 complete: 2026/2027 plan and cascading matrix active.';
END $$;
