-- ============================================================
-- CUSTOMER BASE — S.N. 2 CONFIGURATION
-- 1. Add cascade rules for customer_base indicator
--    BM=10%, BCSM=20%, OM=15%, RO=15%, CSO=40% (pool divided by active CSOs)
-- 2. Confirm Arsi Negele Branch Plan July–June targets for Customer Base
-- 3. Shift indicator_order: Customer Base → order 2, subsequent indicators shift
-- ============================================================

DO $$
DECLARE
  v_period TEXT := '2026/2027';
  v_branch TEXT := 'Arsi Negele Branch';
BEGIN

  -- ── 1. SEED CUSTOMER BASE CASCADE RULES ────────────────────────────────────
  -- BM=10%, BCSM=20%, OM=15%, RO=15%, CSO=40% (pool; divided by active CSO count at runtime)
  INSERT INTO public.plan_cascade_rules
    (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
     position_title, cascade_percentage, is_active, branch_name)
  VALUES
    (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base',
     'Branch Manager', 10, true, v_branch),
    (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base',
     'Business & Customer Service Manager', 20, true, v_branch),
    (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base',
     'Operations Manager', 15, true, v_branch),
    (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base',
     'Relationship Officer', 15, true, v_branch),
    (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base',
     'Customer Service Officer', 40, true, v_branch)
  ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    fiscal_year            = EXCLUDED.fiscal_year,
    cascade_percentage     = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    branch_name            = EXCLUDED.branch_name,
    is_active              = true,
    updated_at             = now();

  -- ── 2. CONFIRM CUSTOMER BASE BRANCH PLAN TARGETS (July–June) ───────────────
  -- These are the authoritative Arsi Negele Branch monthly targets.
  -- Values match the specification exactly.
  INSERT INTO public.branch_plans
    (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
     july_value, august_value, september_value, october_value, november_value, december_value,
     january_value, february_value, march_value, april_value, may_value, june_value,
     is_percentage, cascade_indicator_key)
  VALUES
    (v_branch, v_period, v_period, 'Customer Base', 'Digital', 2,
     339.68, 679.36, 1061.50, 1401.18, 1740.86, 2123.00,
     2462.68, 2802.36, 3184.50, 3524.18, 3863.86, 4246.00,
     false, 'customer_base')
  ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
    fiscal_year            = EXCLUDED.fiscal_year,
    indicator_order        = 2,
    july_value             = EXCLUDED.july_value,
    august_value           = EXCLUDED.august_value,
    september_value        = EXCLUDED.september_value,
    october_value          = EXCLUDED.october_value,
    november_value         = EXCLUDED.november_value,
    december_value         = EXCLUDED.december_value,
    january_value          = EXCLUDED.january_value,
    february_value         = EXCLUDED.february_value,
    march_value            = EXCLUDED.march_value,
    april_value            = EXCLUDED.april_value,
    may_value              = EXCLUDED.may_value,
    june_value             = EXCLUDED.june_value,
    cascade_indicator_key  = 'customer_base',
    updated_at             = now();

  -- ── 3. SHIFT INDICATOR ORDERS: Customer Base = 2, rest shift up ────────────
  -- Deposit stays at 1.
  -- Customer Base is now 2.
  -- All indicators that were order >= 2 (except Customer Base) shift to order+1.
  -- This preserves the complete indicator structure without deleting anything.

  -- First bump all indicators with order >= 2 (except Customer Base) by 1
  -- to make room for Customer Base at position 2.
  UPDATE public.branch_plans
  SET indicator_order = indicator_order + 1
  WHERE branch_name = v_branch
    AND plan_period = v_period
    AND indicator_name != 'Customer Base'
    AND indicator_order >= 2;

  -- Now set Customer Base to exactly order 2
  UPDATE public.branch_plans
  SET indicator_order = 2
  WHERE branch_name = v_branch
    AND plan_period = v_period
    AND indicator_name = 'Customer Base';

  RAISE NOTICE 'Customer Base cascade rules seeded and indicator_order set to 2 for Arsi Negele Branch 2026/2027.';
END $$;
