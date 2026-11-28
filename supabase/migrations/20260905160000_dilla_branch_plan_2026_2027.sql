-- ============================================================
-- DILLA BRANCH PLAN — 2026/2027
-- Awash Bank — Dilla Branch
-- ============================================================
-- SOURCE: Authoritative image.png supplied by user
-- ISOLATION: All records tagged branch_name = 'Dilla Branch'
-- CASCADING: Same rules as Arsi Negele Branch (copy rules, NOT values)
-- CSO ALLOCATION: Dynamic — computed at runtime from active Dilla employees
-- ============================================================

-- ── STEP 1: REMOVE OLD DILLA PLAN DATA (if any) ─────────────────────────────
DO $$
BEGIN
  DELETE FROM public.branch_plans
  WHERE branch_name ILIKE '%dilla%'
    AND plan_period = '2026/2027';

  DELETE FROM public.plan_cascade_rules
  WHERE branch_name ILIKE '%dilla%'
    AND plan_period = '2026/2027';

  RAISE NOTICE 'Old Dilla 2026/2027 plan data cleared.';
END $$;

-- ── STEP 2: SEED DILLA 2026/2027 BRANCH PLAN ────────────────────────────────
-- Monthly values are CUMULATIVE (running totals) as shown in the image.
-- Financial values stored in thousands (ETB × 1000) — app multiplies by 1000.
-- Count/Volume indicators stored as-is.

DO $$
DECLARE
  v_branch TEXT := 'Dilla Branch';
  v_period TEXT := '2026/2027';
BEGIN

-- ── AGGREGATE DEPOSIT (Conventional + IFB) ───────────────────────────────────
-- Annual Target: 160,056 | Monthly: Jul=8,003 Aug=19,207 Sep=33,612 Oct=48,017
--   Nov=63,222 Dec=78,427 Jan=91,232 Feb=104,036 Mar=116,841 Apr=131,246 May=145,651 Jun=160,056

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Deposit', 'Deposit', 1,
   8003, 19207, 33612, 48017, 63222, 78427,
   91232, 104036, 116841, 131246, 145651, 160056,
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

-- ── SAVING DEPOSIT ────────────────────────────────────────────────────────────
-- Annual: 148,272 | Monthly from image: Jul=7,414 Aug=17,793 Sep=31,137 Oct=44,482
--   Nov=58,567 Dec=72,653 Jan=84,515 Feb=96,377 Mar=108,238 Apr=121,583 May=134,927 Jun=148,272

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Saving Deposit', 'Deposit', 2,
   7414, 17793, 31137, 44482, 58567, 72653,
   84515, 96377, 108238, 121583, 134927, 148272,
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

-- ── DEMAND DEPOSIT ────────────────────────────────────────────────────────────
-- Annual: 11,784 | Monthly: Jul=589 Aug=1,414 Sep=2,475 Oct=3,535 Nov=4,655 Dec=5,774
--   Jan=6,717 Feb=7,660 Mar=8,602 Apr=9,663 May=10,723 Jun=11,784

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Demand Deposit', 'Deposit', 3,
   589, 1414, 2475, 3535, 4655, 5774,
   6717, 7660, 8602, 9663, 10723, 11784,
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

-- ── CONVENTIONAL DEPOSIT ──────────────────────────────────────────────────────
-- Annual: 119,024 | Monthly: Jul=5,951 Aug=14,283 Sep=24,995 Oct=35,707 Nov=47,014 Dec=58,322
--   Jan=67,844 Feb=77,365 Mar=86,887 Apr=97,599 May=108,312 Jun=119,024

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Conventional Deposit', 'Deposit', 4,
   5951, 14283, 24995, 35707, 47014, 58322,
   67844, 77365, 86887, 97599, 108312, 119024,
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

-- ── CONVENTIONAL SAVING ───────────────────────────────────────────────────────
-- Annual: 110,537 | Monthly: Jul=5,527 Aug=13,264 Sep=23,213 Oct=33,161 Nov=43,662 Dec=54,163
--   Jan=63,006 Feb=71,849 Mar=80,692 Apr=90,640 May=100,588 Jun=110,537

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Saving Saving', 'Deposit', 5,
   5527, 13264, 23213, 33161, 43662, 54163,
   63006, 71849, 80692, 90640, 100588, 110537,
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

-- ── CONVENTIONAL DEMAND ───────────────────────────────────────────────────────
-- Annual: 8,487 | Monthly: Jul=424 Aug=1,018 Sep=1,782 Oct=2,546 Nov=3,352 Dec=4,159
--   Jan=4,838 Feb=5,517 Mar=6,196 Apr=6,959 May=7,723 Jun=8,487

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Demand Deposit Conv', 'Deposit', 6,
   424, 1018, 1782, 2546, 3352, 4159,
   4838, 5517, 6196, 6959, 7723, 8487,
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

-- ── IFB DEPOSIT ───────────────────────────────────────────────────────────────
-- Annual: 41,032 | Monthly: Jul=2,052 Aug=4,924 Sep=8,617 Oct=12,310 Nov=16,208 Dec=20,106
--   Jan=23,388 Feb=26,671 Mar=29,953 Apr=33,646 May=37,339 Jun=41,032

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'IFB Deposit', 'Deposit', 7,
   2052, 4924, 8617, 12310, 16208, 20106,
   23388, 26671, 29953, 33646, 37339, 41032,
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

-- ── WADIAH ────────────────────────────────────────────────────────────────────
-- Annual: 37,735 | Monthly: Jul=1,887 Aug=4,528 Sep=7,924 Oct=11,321 Nov=14,905 Dec=18,490
--   Jan=21,509 Feb=24,528 Mar=27,547 Apr=30,943 May=34,339 Jun=37,735

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Wadiah', 'Deposit', 8,
   1887, 4528, 7924, 11321, 14905, 18490,
   21509, 24528, 27547, 30943, 34339, 37735,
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

-- ── AMANA ─────────────────────────────────────────────────────────────────────
-- Annual: 3,297 | Monthly: Jul=165 Aug=396 Sep=692 Oct=989 Nov=1,302 Dec=1,615
--   Jan=1,879 Feb=2,143 Mar=2,407 Apr=2,703 May=3,000 Jun=3,297

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Amana', 'Deposit', 9,
   165, 396, 692, 989, 1302, 1615,
   1879, 2143, 2407, 2703, 3000, 3297,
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

-- ── RETAIL DEPOSIT ────────────────────────────────────────────────────────────
-- Annual: 109,545 | Monthly: Jul=5,477 Aug=13,145 Sep=23,004 Oct=32,863 Nov=43,270 Dec=53,677
--   Jan=62,440 Feb=71,204 Mar=79,968 Apr=89,827 May=99,686 Jun=109,545

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Retail Deposit', 'Deposit', 10,
   5477, 13145, 23004, 32863, 43270, 53677,
   62440, 71204, 79968, 89827, 99686, 109545,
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

-- ── CONVENTIONAL RETAIL ───────────────────────────────────────────────────────
-- Annual: 68,513 | Monthly: Jul=3,426 Aug=8,222 Sep=14,388 Oct=20,554 Nov=27,063 Dec=33,571
--   Jan=39,052 Feb=44,533 Mar=50,014 Apr=56,180 May=62,347 Jun=68,513

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Convetional Retail', 'Deposit', 11,
   3426, 8222, 14388, 20554, 27063, 33571,
   39052, 44533, 50014, 56180, 62347, 68513,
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

-- ── IFB RETAIL ────────────────────────────────────────────────────────────────
-- Annual: 41,032 | Monthly: Jul=2,052 Aug=4,924 Sep=8,617 Oct=12,310 Nov=16,208 Dec=20,106
--   Jan=23,388 Feb=26,671 Mar=29,953 Apr=33,646 May=37,339 Jun=41,032

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'IFB Retail', 'Deposit', 12,
   2052, 4924, 8617, 12310, 16208, 20106,
   23388, 26671, 29953, 33646, 37339, 41032,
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

-- ── SEGMENT DEPOSIT ───────────────────────────────────────────────────────────
-- Annual: 50,511 | Monthly: Jul=2,526 Aug=6,061 Sep=10,607 Oct=15,153 Nov=19,952 Dec=24,750
--   Jan=28,791 Feb=32,832 Mar=36,873 Apr=41,419 May=45,965 Jun=50,511

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Segment Deposit', 'Deposit', 13,
   2526, 6061, 10607, 15153, 19952, 24750,
   28791, 32832, 36873, 41419, 45965, 50511,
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

-- ── RETAIL DEPOSIT <20 MILL ───────────────────────────────────────────────────
-- Annual: 104,115 | Monthly: Jul=5,206 Aug=12,494 Sep=21,864 Oct=31,234 Nov=41,125 Dec=51,016
--   Jan=59,345 Feb=67,674 Mar=76,004 Apr=85,374 May=94,744 Jun=104,115

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Retail Deposit <20 mill', 'Deposit', 14,
   5206, 12494, 21864, 31234, 41125, 51016,
   59345, 67674, 76004, 85374, 94744, 104115,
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

-- ── CONV RETAIL <20M ──────────────────────────────────────────────────────────
-- Annual: 57,844 | Monthly: Jul=2,892 Aug=6,941 Sep=12,147 Oct=17,353 Nov=22,848 Dec=28,344
--   Jan=32,971 Feb=37,599 Mar=42,226 Apr=47,432 May=52,638 Jun=57,844

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Conv Retail <20 mill', 'Deposit', 15,
   2892, 6941, 12147, 17353, 22848, 28344,
   32971, 37599, 42226, 47432, 52638, 57844,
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

-- ── IFB RETAIL <20M ───────────────────────────────────────────────────────────
-- Annual: 39,287 | Monthly: Jul=1,964 Aug=4,714 Sep=8,250 Oct=11,786 Nov=15,518 Dec=19,251
--   Jan=22,394 Feb=25,536 Mar=28,679 Apr=32,215 May=35,751 Jun=39,287

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'IFB Retail <20 mill', 'Deposit', 16,
   1964, 4714, 8250, 11786, 15518, 19251,
   22394, 25536, 28679, 32215, 35751, 39287,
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

-- ── AGGREGATE LOANS & ADVANCES ────────────────────────────────────────────────
-- Annual: 82,265 | Monthly: Jul=4,113 Aug=9,872 Sep=17,276 Oct=24,680 Nov=32,495 Dec=40,310
--   Jan=46,891 Feb=53,472 Mar=60,054 Apr=67,458 May=74,861 Jun=82,265

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Loans', 'Loan', 17,
   4113, 9872, 17276, 24680, 32495, 40310,
   46891, 53472, 60054, 67458, 74861, 82265,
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

-- ── CONVENTIONAL LOAN ─────────────────────────────────────────────────────────
-- Annual: 58,101 | Monthly: Jul=2,905 Aug=6,972 Sep=12,201 Oct=17,430 Nov=22,950 Dec=28,470
--   Jan=33,118 Feb=37,766 Mar=42,414 Apr=47,643 May=52,872 Jun=58,101

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Conventional Loan', 'Loan', 18,
   2905, 6972, 12201, 17430, 22950, 28470,
   33118, 37766, 42414, 47643, 52872, 58101,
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

-- ── IFB FINANCING ─────────────────────────────────────────────────────────────
-- Annual: 23,342 | Monthly: Jul=1,167 Aug=2,801 Sep=4,902 Oct=7,003 Nov=9,220 Dec=11,438
--   Jan=13,305 Feb=15,172 Mar=17,040 Apr=19,140 May=21,241 Jun=23,342

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'IFB Financing', 'Loan', 19,
   1167, 2801, 4902, 7003, 9220, 11438,
   13305, 15172, 17040, 19140, 21241, 23342,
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

-- ── LOAN/DEPOSIT RATIO ────────────────────────────────────────────────────────
-- Target: 36% (constant across months)

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Loan/Deposit Ratio (%)', 'Loan', 20,
   31, 31, 32, 32, 33, 34,
   34, 35, 35, 35, 36, 36,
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

-- ── NPL RATIO ─────────────────────────────────────────────────────────────────
-- Target: <2% (constant)

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'NPL Ratio (%)', 'Loan', 21,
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

-- ── TOTAL DEPOSIT ACCOUNT (Customer Base) ────────────────────────────────────
-- Annual: 4,046 | Monthly: Jul=324 Aug=647 Sep=1,012 Oct=1,335 Nov=1,659 Dec=2,023
--   Jan=2,347 Feb=2,671 Mar=3,035 Apr=3,358 May=3,682 Jun=4,046

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Customer Base', 'Digital', 22,
   324, 647, 1012, 1335, 1659, 2023,
   2347, 2671, 3035, 3358, 3682, 4046,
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

-- ── CONVENTIONAL ACCOUNT ──────────────────────────────────────────────────────
-- Annual: 3,077 | Monthly: Jul=246 Aug=492 Sep=769 Oct=1,015 Nov=1,262 Dec=1,539
--   Jan=1,785 Feb=2,031 Mar=2,308 Apr=2,554 May=2,800 Jun=3,077

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Conventional Account', 'Account', 23,
   246, 492, 769, 1015, 1262, 1539,
   1785, 2031, 2308, 2554, 2800, 3077,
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

-- ── IFB ACCOUNT ───────────────────────────────────────────────────────────────
-- Annual: 969 | Monthly: Jul=78 Aug=155 Sep=242 Oct=320 Nov=397 Dec=485
--   Jan=562 Feb=640 Mar=727 Apr=805 May=882 Jun=969

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'IFB Account', 'Account', 24,
   78, 155, 242, 320, 397, 485,
   562, 640, 727, 805, 882, 969,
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
-- Annual: 999 | Monthly: Jul=80 Aug=160 Sep=250 Oct=330 Nov=410 Dec=500
--   Jan=579 Feb=659 Mar=749 Apr=829 May=909 Jun=999

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'ATM Card Issuance', 'Digital', 25,
   80, 160, 250, 330, 410, 500,
   579, 659, 749, 829, 909, 999,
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
-- Annual: 2,905 | Monthly: Jul=232 Aug=465 Sep=726 Oct=958 Nov=1,191 Dec=1,452
--   Jan=1,685 Feb=1,917 Mar=2,178 Apr=2,411 May=2,643 Jun=2,905

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Mobile Banking', 'Digital', 26,
   232, 465, 726, 958, 1191, 1452,
   1685, 1917, 2178, 2411, 2643, 2905,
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
-- Annual: 2 | Monthly: Jul=0 Aug=0 Sep=1 Oct=1 Nov=1 Dec=1 Jan=1 Feb=1 Mar=1 Apr=2 May=2 Jun=2

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Internet Banking', 'Digital', 27,
   0, 0, 1, 1, 1, 1,
   1, 1, 1, 2, 2, 2,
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
-- Annual: 7 | Monthly: Jul=7 Aug=7 Sep=7 Oct=7 Nov=7 Dec=7 Jan=7 Feb=7 Mar=7 Apr=7 May=7 Jun=7

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Agent', 'Digital', 28,
   7, 7, 7, 7, 7, 7,
   7, 7, 7, 7, 7, 7,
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
-- Annual: 10 | Monthly: Jul=0 Aug=0 Sep=0 Oct=1 Nov=2 Dec=3 Jan=4 Feb=5 Mar=6 Apr=9 May=9 Jun=10

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'POS Terminal', 'Digital', 29,
   0, 0, 0, 1, 2, 3,
   4, 5, 6, 9, 9, 10,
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
-- Annual: 650 | Monthly: Jul=52 Aug=104 Sep=163 Oct=215 Nov=267 Dec=325
--   Jan=377 Feb=429 Mar=488 Apr=540 May=592 Jun=650

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Merchant Biller', 'Digital', 30,
   52, 104, 163, 215, 267, 325,
   377, 429, 488, 540, 592, 650,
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
-- Annual: 3 | Monthly: Jul=1 Aug=1 Sep=1 Oct=1 Nov=2 Dec=2 Jan=2 Feb=2 Mar=3 Apr=3 May=3 Jun=3

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'School', 'Digital', 31,
   1, 1, 1, 1, 2, 2,
   2, 2, 3, 3, 3, 3,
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
-- Annual: 3,174 | Monthly: Jul=254 Aug=508 Sep=794 Oct=1,047 Nov=1,301 Dec=1,587
--   Jan=1,841 Feb=2,095 Mar=2,381 Apr=2,635 May=2,888 Jun=3,174

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Minimum of Birr 1000', 'Account', 32,
   254, 508, 794, 1047, 1301, 1587,
   1841, 2095, 2381, 2635, 2888, 3174,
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
-- Annual: 4,046 | Monthly: Jul=324 Aug=647 Sep=1,012 Oct=1,335 Nov=1,659 Dec=2,023
--   Jan=2,347 Feb=2,671 Mar=3,035 Apr=3,358 May=3,682 Jun=4,046

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Minimum of Birr 50', 'Account', 33,
   324, 647, 1012, 1335, 1659, 2023,
   2347, 2671, 3035, 3358, 3682, 4046,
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
-- Annual: 4,765 | Monthly: Jul=381 Aug=762 Sep=1,191 Oct=1,573 Nov=1,954 Dec=2,383
--   Jan=2,764 Feb=3,145 Mar=3,574 Apr=3,955 May=4,337 Jun=4,765

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Inactive Accounts', 'Account', 34,
   381, 762, 1191, 1573, 1954, 2383,
   2764, 3145, 3574, 3955, 4337, 4765,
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
-- Annual: 1,061 | Monthly: Jul=85 Aug=170 Sep=265 Oct=350 Nov=435 Dec=531
--   Jan=615 Feb=700 Mar=796 Apr=881 May=966 Jun=1,061

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Zero Balance Accounts', 'Account', 35,
   85, 170, 265, 350, 435, 531,
   615, 700, 796, 881, 966, 1061,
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
-- Annual: 795 | Monthly: Jul=64 Aug=127 Sep=199 Oct=262 Nov=326 Dec=398
--   Jan=461 Feb=525 Mar=596 Apr=660 May=723 Jun=795

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active ATM Card', 'Digital', 36,
   64, 127, 199, 262, 326, 398,
   461, 525, 596, 660, 723, 795,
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
-- Annual: 2,015 | Monthly: Jul=161 Aug=322 Sep=504 Oct=665 Nov=826 Dec=1,007
--   Jan=1,168 Feb=1,330 Mar=1,511 Apr=1,672 May=1,833 Jun=2,015

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active MB Users', 'Digital', 37,
   161, 322, 504, 665, 826, 1007,
   1168, 1330, 1511, 1672, 1833, 2015,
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
-- Annual: 1 | Monthly: Jul=0 Aug=0 Sep=0 Oct=0 Nov=0 Dec=0 Jan=1 Feb=1 Mar=1 Apr=1 May=1 Jun=1

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active IB', 'Digital', 38,
   0, 0, 0, 0, 0, 0,
   1, 1, 1, 1, 1, 1,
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
-- Annual: 6 | Monthly: Jul=1 Aug=1 Sep=2 Oct=2 Nov=3 Dec=3 Jan=4 Feb=4 Mar=4 Apr=5 May=5 Jun=6

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active Agent', 'Digital', 39,
   1, 1, 2, 2, 3, 3,
   4, 4, 4, 5, 5, 6,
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
-- Annual: 9 | Monthly: Jul=0 Aug=0 Sep=0 Oct=0 Nov=1 Dec=2 Jan=3 Feb=4 Mar=5 Apr=6 May=9 Jun=9

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active POS', 'Digital', 40,
   0, 0, 0, 0, 1, 2,
   3, 4, 5, 6, 9, 9,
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
-- Annual: 594 | Monthly: Jul=48 Aug=95 Sep=149 Oct=196 Nov=244 Dec=297
--   Jan=345 Feb=392 Mar=446 Apr=493 May=541 Jun=594

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active Merchant/Billers', 'Digital', 41,
   48, 95, 149, 196, 244, 297,
   345, 392, 446, 493, 541, 594,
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
-- Annual: 2 | Monthly: Jul=0 Aug=1 Sep=1 Oct=1 Nov=1 Dec=2 Jan=2 Feb=2 Mar=2 Apr=2 May=2 Jun=2

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Active Schools', 'Digital', 42,
   0, 1, 1, 1, 1, 2,
   2, 2, 2, 2, 2, 2,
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
-- Annual: 8,595 | Monthly: Jul=688 Aug=1,375 Sep=2,149 Oct=2,836 Nov=3,524 Dec=4,297
--   Jan=4,985 Feb=5,673 Mar=6,446 Apr=7,134 May=7,821 Jun=8,595

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Total Digital Transaction Value', 'Digital', 43,
   688, 1375, 2149, 2836, 3524, 4297,
   4985, 5673, 6446, 7134, 7821, 8595,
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
-- Annual: 81% | Monthly: Jul=78% Aug=78% Sep=78% Oct=79% Nov=79% Dec=79%
--   Jan=79% Feb=80% Mar=80% Apr=80% May=81% Jun=81%

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'DC % Value', 'Digital', 44,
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
-- Annual: 1,160,797 | Monthly: Jul=92,864 Aug=185,728 Sep=290,199 Oct=383,063 Nov=475,927 Dec=580,398
--   Jan=673,262 Feb=766,126 Mar=870,598 Apr=963,461 May=1,056,325 Jun=1,160,797

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Total Digital Transaction Volume', 'Digital', 45,
   92864, 185728, 290199, 383063, 475927, 580398,
   673262, 766126, 870598, 963461, 1056325, 1160797,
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
-- Annual: 92% | Monthly: Jul=87% Aug=87% Sep=88% Oct=88% Nov=89% Dec=89%
--   Jan=90% Feb=90% Mar=91% Apr=91% May=92% Jun=92%

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'DC % Volume', 'Digital', 46,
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

-- ── FOREIGN CURRENCY — EXPORT ─────────────────────────────────────────────────
-- Annual: 300 | Monthly: Jul=29 Aug=61 Sep=82 Oct=106 Nov=125 Dec=147
--   Jan=167 Feb=189 Mar=220 Apr=247 May=275 Jun=300

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Foreign Currency', 'FCY', 47,
   29, 61, 82, 106, 125, 147,
   167, 189, 220, 247, 275, 300,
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
-- Annual: 349 | Monthly: Jul=33 Aug=71 Sep=95 Oct=123 Nov=146 Dec=171
--   Jan=194 Feb=220 Mar=256 Apr=287 May=320 Jun=349

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'SWIFT', 'FCY', 48,
   33, 71, 95, 123, 146, 171,
   194, 220, 256, 287, 320, 349,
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
-- Annual: 30 | Monthly: Jul=3 Aug=6 Sep=8 Oct=10 Nov=12 Dec=15
--   Jan=16 Feb=19 Mar=22 Apr=24 May=27 Jun=30

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Remittance', 'FCY', 49,
   3, 6, 8, 10, 12, 15,
   16, 19, 22, 24, 27, 30,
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

-- ── CASH PURCHASE ─────────────────────────────────────────────────────────────
-- Annual: 0 (all months zero)

INSERT INTO public.branch_plans
  (branch_name, plan_period, fiscal_year, indicator_name, indicator_category, indicator_order,
   july_value, august_value, september_value, october_value, november_value, december_value,
   january_value, february_value, march_value, april_value, may_value, june_value,
   is_percentage, cascade_indicator_key)
VALUES
  (v_branch, v_period, v_period, 'Cash Purchase', 'FCY', 50,
   0, 0, 0, 0, 0, 0,
   0, 0, 0, 0, 0, 0,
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

  RAISE NOTICE 'Dilla Branch 2026/2027 plan data seeded successfully.';
END $$;

-- ── STEP 3: UPDATE UNIQUE INDEX TO INCLUDE branch_name ──────────────────────
-- The existing unique index on plan_cascade_rules is (plan_period, indicator_key, position_title).
-- This prevents multi-branch cascade rules. We must extend it to include branch_name.

DO $$
BEGIN
  -- Drop old unique index if it doesn't include branch_name
  IF EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE tablename = 'plan_cascade_rules'
      AND indexname = 'idx_plan_cascade_rules_unique_key'
  ) THEN
    DROP INDEX IF EXISTS idx_plan_cascade_rules_unique_key;
    RAISE NOTICE 'Dropped old plan_cascade_rules unique index.';
  END IF;
END $$;

-- Recreate unique index including branch_name for multi-branch isolation
CREATE UNIQUE INDEX IF NOT EXISTS idx_plan_cascade_rules_unique_branch_key
ON public.plan_cascade_rules (plan_period, indicator_key, position_title, branch_name);

-- ── STEP 4: SEED DILLA CASCADING RULES ──────────────────────────────────────
-- Copy the SAME cascading percentages from Arsi Negele.
-- Only the branch_name changes — all percentages are identical.
-- CSO individual allocation is computed dynamically at runtime.

DO $$
DECLARE
  v_period TEXT := '2026/2027';
  v_branch TEXT := 'Dilla Branch';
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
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
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
  is_active = true,
  updated_at = now();

-- ── DIGITAL TRANSACTION VALUE (BM=10, BCSM=15, OM=25, RO=15, CSO=35) ────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Business & Customer Service Manager', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Operations Manager', 25, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_value', 'Digital Transaction Value', 'Total Digital Transaction Value', 'Customer Service Officer', 35, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
  is_active = true,
  updated_at = now();

-- ── DIGITAL TRANSACTION VOLUME (BM=10, BCSM=15, OM=25, RO=15, CSO=35) ───────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Business & Customer Service Manager', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Operations Manager', 25, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'digital_txn_volume', 'Digital Transaction Volume', 'Total Digital Transaction Volume', 'Customer Service Officer', 35, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
  is_active = true,
  updated_at = now();

-- ── CUSTOMER BASE (BM=10, BCSM=20, OM=15, RO=15, CSO=40) ────────────────────

INSERT INTO public.plan_cascade_rules
  (plan_period, fiscal_year, indicator_key, indicator_display_name, indicator_name,
   position_title, cascade_percentage, is_active, branch_name)
VALUES
  (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base', 'Branch Manager', 10, true, v_branch),
  (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base', 'Business & Customer Service Manager', 20, true, v_branch),
  (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base', 'Operations Manager', 15, true, v_branch),
  (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base', 'Relationship Officer', 15, true, v_branch),
  (v_period, v_period, 'customer_base', 'Customer Base', 'Customer Base', 'Customer Service Officer', 40, true, v_branch)
ON CONFLICT (plan_period, indicator_key, position_title, branch_name) DO UPDATE SET
  cascade_percentage = EXCLUDED.cascade_percentage,
  is_active = true,
  updated_at = now();

  RAISE NOTICE 'Dilla Branch 2026/2027 cascading rules seeded successfully.';
END $$;

-- ── STEP 4: ENSURE DILLA BRANCH IS IN AUTHORIZED BRANCHES ───────────────────
-- Ensure hussienh (super admin) can see Dilla Branch in the plan dashboard selector.
-- The get_authorized_branches_for_user RPC already returns all branches for super_admin.
-- This step ensures Dilla Branch appears in the staff_users table (already exists from earlier migration).

-- Verify Dilla Branch employees exist and are active
DO $$
DECLARE
  v_count INT;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM public.staff_users
  WHERE branch ILIKE '%dilla%' AND is_active = true;

  RAISE NOTICE 'Active Dilla Branch employees: %', v_count;
END $$;

-- ── STEP 5: CREATE DILLA INDIVIDUAL TARGETS VIEW ────────────────────────────
-- Dynamic view that computes per-individual targets for Dilla Branch.
-- CSO count is always fetched live from active Dilla employees.

CREATE OR REPLACE VIEW public.dilla_individual_targets AS
WITH headcount AS (
  SELECT
    COUNT(*) FILTER (
      WHERE (lower(position) LIKE '%customer service officer%'
          OR lower(position) LIKE '%cso%')
        AND is_active = true
    )::int AS n_cso,
    COUNT(*) FILTER (
      WHERE (lower(position) LIKE '%relationship officer%'
          OR lower(position) LIKE '%\mro\m%')
        AND is_active = true
    )::int AS n_ro
  FROM public.staff_users
  WHERE lower(branch) LIKE '%dilla%'
),
cascade_rules AS (
  SELECT
    indicator_key,
    indicator_display_name,
    position_title,
    cascade_percentage
  FROM public.plan_cascade_rules
  WHERE branch_name ILIKE '%dilla%'
    AND plan_period = '2026/2027'
    AND is_active = true
),
branch_targets AS (
  SELECT
    indicator_name,
    cascade_indicator_key AS indicator_key,
    june_value AS annual_target
  FROM public.branch_plans
  WHERE branch_name ILIKE '%dilla%'
    AND plan_period = '2026/2027'
)
SELECT
  bt.indicator_name,
  bt.indicator_key,
  bt.annual_target,
  cr.position_title,
  cr.cascade_percentage,
  h.n_ro,
  h.n_cso,
  -- Individual target based on position
  CASE
    WHEN cr.position_title = 'Customer Service Officer' AND h.n_cso > 0
      THEN ROUND(bt.annual_target * (cr.cascade_percentage / 100.0) / h.n_cso, 4)
    WHEN cr.position_title = 'Relationship Officer' AND h.n_ro > 0
      THEN ROUND(bt.annual_target * (cr.cascade_percentage / 100.0) / h.n_ro, 4)
    ELSE
      ROUND(bt.annual_target * (cr.cascade_percentage / 100.0), 4)
  END AS individual_target,
  -- Individual cascade percentage
  CASE
    WHEN cr.position_title = 'Customer Service Officer' AND h.n_cso > 0
      THEN ROUND(cr.cascade_percentage / h.n_cso::numeric, 4)
    WHEN cr.position_title = 'Relationship Officer' AND h.n_ro > 0
      THEN ROUND(cr.cascade_percentage / h.n_ro::numeric, 4)
    ELSE cr.cascade_percentage
  END AS individual_cascade_pct
FROM branch_targets bt
JOIN cascade_rules cr ON cr.indicator_key = bt.indicator_key
CROSS JOIN headcount h
WHERE bt.indicator_key IS NOT NULL;

-- Grant read access
GRANT SELECT ON public.dilla_individual_targets TO authenticated;
GRANT SELECT ON public.dilla_individual_targets TO anon;

-- ── DONE ─────────────────────────────────────────────────────────────────────
DO $$
BEGIN
  RAISE NOTICE 'Migration 20260905160000 complete: Dilla Branch 2026/2027 plan active.';
END $$;
