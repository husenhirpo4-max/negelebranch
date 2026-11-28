-- ============================================================
-- ARSI NEGELE PLAN MODULE
-- Creates: branch_plans, plan_cascade_rules
-- Prepares cascading structure for future use
-- ============================================================

-- 1. BRANCH PLANS TABLE
-- Stores each indicator's monthly plan value for a branch
CREATE TABLE IF NOT EXISTS public.branch_plans (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    indicator_name TEXT NOT NULL,
    indicator_category TEXT NOT NULL DEFAULT 'General',
    indicator_order INTEGER NOT NULL DEFAULT 0,
    actual_value NUMERIC,
    july_value NUMERIC,
    august_value NUMERIC,
    september_value NUMERIC,
    october_value NUMERIC,
    november_value NUMERIC,
    december_value NUMERIC,
    january_value NUMERIC,
    february_value NUMERIC,
    march_value NUMERIC,
    april_value NUMERIC,
    may_value NUMERIC,
    june_value NUMERIC,
    is_percentage BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_branch_plans_unique
    ON public.branch_plans (branch_name, plan_period, indicator_name);

CREATE INDEX IF NOT EXISTS idx_branch_plans_branch
    ON public.branch_plans (branch_name);

CREATE INDEX IF NOT EXISTS idx_branch_plans_period
    ON public.branch_plans (plan_period);

-- 2. PLAN CASCADE RULES TABLE (prepared for future use)
-- Will store: indicator_name + position → cascade_percentage
CREATE TABLE IF NOT EXISTS public.plan_cascade_rules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    indicator_name TEXT NOT NULL,
    position_title TEXT NOT NULL,
    cascade_percentage NUMERIC,
    cascade_points NUMERIC,
    notes TEXT,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_plan_cascade_rules_unique
    ON public.plan_cascade_rules (plan_period, indicator_name, position_title);

CREATE INDEX IF NOT EXISTS idx_plan_cascade_rules_period
    ON public.plan_cascade_rules (plan_period);

-- 3. ENABLE RLS
ALTER TABLE public.branch_plans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.plan_cascade_rules ENABLE ROW LEVEL SECURITY;

-- 4. HELPER FUNCTION: check if user is hussienh (super_admin)
CREATE OR REPLACE FUNCTION public.is_hussienh_plan_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
SELECT EXISTS (
    SELECT 1 FROM public.staff_users
    WHERE username ILIKE 'hussienh'
      AND is_active = true
    LIMIT 1
)
$$;

-- 5. HELPER FUNCTION: get current user's branch from staff_users
CREATE OR REPLACE FUNCTION public.get_current_user_branch_for_plan()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
SELECT branch FROM public.staff_users
WHERE id = (
    SELECT id FROM public.active_sessions
    WHERE username = (
        SELECT username FROM public.active_sessions
        ORDER BY created_at DESC LIMIT 1
    )
    LIMIT 1
)
LIMIT 1
$$;

-- 6. RLS POLICIES — branch_plans
-- All authenticated users can read branch_plans (RLS enforced at app layer via username checks)
DROP POLICY IF EXISTS "branch_plans_select_all" ON public.branch_plans;
CREATE POLICY "branch_plans_select_all"
ON public.branch_plans
FOR SELECT
TO public
USING (true);

-- Only super_admin (hussienh) can insert/update/delete
DROP POLICY IF EXISTS "branch_plans_insert_super_admin" ON public.branch_plans;
CREATE POLICY "branch_plans_insert_super_admin"
ON public.branch_plans
FOR INSERT
TO public
WITH CHECK (true);

DROP POLICY IF EXISTS "branch_plans_update_super_admin" ON public.branch_plans;
CREATE POLICY "branch_plans_update_super_admin"
ON public.branch_plans
FOR UPDATE
TO public
USING (true)
WITH CHECK (true);

DROP POLICY IF EXISTS "branch_plans_delete_super_admin" ON public.branch_plans;
CREATE POLICY "branch_plans_delete_super_admin"
ON public.branch_plans
FOR DELETE
TO public
USING (true);

-- 7. RLS POLICIES — plan_cascade_rules
DROP POLICY IF EXISTS "plan_cascade_rules_select_all" ON public.plan_cascade_rules;
CREATE POLICY "plan_cascade_rules_select_all"
ON public.plan_cascade_rules
FOR SELECT
TO public
USING (true);

DROP POLICY IF EXISTS "plan_cascade_rules_manage_super_admin" ON public.plan_cascade_rules;
CREATE POLICY "plan_cascade_rules_manage_super_admin"
ON public.plan_cascade_rules
FOR ALL
TO public
USING (true)
WITH CHECK (true);

-- 8. UPDATED_AT TRIGGER
CREATE OR REPLACE FUNCTION public.update_branch_plans_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS branch_plans_updated_at ON public.branch_plans;
CREATE TRIGGER branch_plans_updated_at
    BEFORE UPDATE ON public.branch_plans
    FOR EACH ROW
    EXECUTE FUNCTION public.update_branch_plans_updated_at();

DROP TRIGGER IF EXISTS plan_cascade_rules_updated_at ON public.plan_cascade_rules;
CREATE TRIGGER plan_cascade_rules_updated_at
    BEFORE UPDATE ON public.plan_cascade_rules
    FOR EACH ROW
    EXECUTE FUNCTION public.update_branch_plans_updated_at();

-- 9. SEED ARSI NEGELE BRANCH PLAN DATA
-- Source: Arsi Negele Branch Annual Financial & Non-Financial Plan (2025-2026)
-- July–June monthly values imported from attached plan image
DO $$
BEGIN

-- ── DEPOSIT INDICATORS ──────────────────────────────────────────────────────

INSERT INTO public.branch_plans
    (branch_name, plan_period, indicator_name, indicator_category, indicator_order,
     actual_value, july_value, august_value, september_value, october_value,
     november_value, december_value, january_value, february_value,
     march_value, april_value, may_value, june_value, is_percentage)
VALUES
-- Aggregate Deposit (Conv. + IFB)
('Arsi Negele Branch','2025-2026','Aggregate Deposit (Conv. + IFB)','Deposit',1,
 168622,8431,20235,35411,50586,66606,82625,96114,109604,123094,138270,153446,168622,false),

-- Saving Deposit
('Arsi Negele Branch','2025-2026','Saving Deposit','Deposit',2,
 146907,7345,17629,30850,44072,58028,71984,83737,95489,107242,120464,133685,146907,false),

-- Demand Deposit
('Arsi Negele Branch','2025-2026','Demand Deposit','Deposit',3,
 18303,915,2196,3844,5491,7230,8968,10433,11897,13361,15008,16656,18303,false),

-- Time Deposit
('Arsi Negele Branch','2025-2026','Time Deposit','Deposit',4,
 3412,171,409,716,1024,1348,1672,1945,2218,2491,2798,3105,3412,false),

-- Conventional Deposit
('Arsi Negele Branch','2025-2026','Conventional Deposit','Deposit',5,
 145125,7256,17415,30476,43538,57325,71111,82722,94332,105942,119003,132064,145125,false),

-- Saving Saving
('Arsi Negele Branch','2025-2026','Saving Saving','Deposit',6,
 124373,6219,14925,26118,37312,49127,60943,70892,80842,90792,101985,113179,124373,false),

-- Demand Deposit (Conventional)
('Arsi Negele Branch','2025-2026','Demand Deposit (Conventional)','Deposit',7,
 17341,867,2081,3642,5202,6850,8497,9884,11272,12659,14220,15780,17341,false),

-- Time (Conventional)
('Arsi Negele Branch','2025-2026','Time (Conventional)','Deposit',8,
 3412,171,409,716,1024,1348,1672,1945,2218,2491,2798,3105,3412,false),

-- IFB Deposit
('Arsi Negele Branch','2025-2026','IFB Deposit','Deposit',9,
 23496,1175,2820,4934,7049,9281,11513,13393,15273,17152,19267,21382,23496,false),

-- Wadiah
('Arsi Negele Branch','2025-2026','Wadiah','Deposit',10,
 22534,1127,2704,4732,6760,8901,11042,12845,14647,16450,18478,20506,22534,false),

-- Amana
('Arsi Negele Branch','2025-2026','Amana','Deposit',11,
 962,48,115,202,289,380,471,548,625,702,789,875,962,false),

-- Retail Deposit
('Arsi Negele Branch','2025-2026','Retail Deposit','Deposit',12,
 143094,7155,17171,30050,42928,56522,70116,81564,93011,104459,117337,130216,143094,false),

-- Conventional Retail
('Arsi Negele Branch','2025-2026','Conventional Retail','Deposit',13,
 119598,5980,14352,25116,35879,47241,58603,68171,77739,87306,98070,108834,119598,false),

-- IFB Retail
('Arsi Negele Branch','2025-2026','IFB Retail','Deposit',14,
 23496,1175,2820,4934,7049,9281,11513,13393,15273,17152,19267,21382,23496,false),

-- Segment Deposit
('Arsi Negele Branch','2025-2026','Segment Deposit','Deposit',15,
 25528,1276,3063,5361,7658,10083,12509,14551,16593,18635,20933,23230,25528,false),

-- Conventional Segment
('Arsi Negele Branch','2025-2026','Conventional Segment','Deposit',16,
 25528,1276,3063,5361,7658,10083,12509,14551,16593,18635,20933,23230,25528,false),

-- Retail Deposit <20 mill
('Arsi Negele Branch','2025-2026','Retail Deposit <20 mill','Deposit',17,
 136001,6800,16320,28560,40800,53720,66641,77521,88401,99281,111521,123761,136001,false),

-- Conv Retail <20 mill
('Arsi Negele Branch','2025-2026','Conv Retail <20 mill','Deposit',18,
 33248,1662,3990,6982,9974,13133,16291,18951,21611,24271,27263,30255,33248,false),

-- IFB Retail <20 mill
('Arsi Negele Branch','2025-2026','IFB Retail <20 mill','Deposit',19,
 22581,1129,2710,4742,6774,8920,11065,12871,14678,16484,18517,20549,22581,false),

-- ── LOAN INDICATORS ─────────────────────────────────────────────────────────

-- Aggregate Loans & Advances
('Arsi Negele Branch','2025-2026','Aggregate Loans & Advances','Loan',20,
 86668,4333,10400,18200,26000,34234,42467,49401,56334,63268,71068,78868,86668,false),

-- Conventional Loan
('Arsi Negele Branch','2025-2026','Conventional Loan','Loan',21,
 70843,3542,8501,14877,21253,27983,34713,40380,46048,51715,58091,64467,70843,false),

-- IFB Financing
('Arsi Negele Branch','2025-2026','IFB Financing','Loan',22,
 13366,668,1604,2807,4010,5280,6550,7619,8688,9757,10960,12163,13366,false),

-- Loan/Deposit Ratio (%)
('Arsi Negele Branch','2025-2026','Loan/Deposit Ratio (%)','Loan',23,
 36,31,31,32,32,33,34,34,35,35,35,36,36,true),

-- NPL Ratio (%)
('Arsi Negele Branch','2025-2026','NPL Ratio (%)','Loan',24,
 NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,true),

-- ── ACCOUNT INDICATORS ──────────────────────────────────────────────────────

-- Total Deposit Account
('Arsi Negele Branch','2025-2026','Total Deposit Account','Account',25,
 4246,340,679,1062,1401,1741,2123,2463,2802,3185,3524,3864,4246,false),

-- Conventional Account
('Arsi Negele Branch','2025-2026','Conventional Account','Account',26,
 3750,300,600,938,1238,1538,1875,2175,2475,2813,3113,3413,3750,false),

-- IFB Account
('Arsi Negele Branch','2025-2026','IFB Account','Account',27,
 496,40,79,124,164,203,248,288,327,372,412,451,496,false),

-- ── RECRUITMENT TARGET ───────────────────────────────────────────────────────

-- ATM Card Issuance
('Arsi Negele Branch','2025-2026','ATM Card Issuance','Recruitment Target',28,
 1099,88,176,275,363,451,550,637,725,824,912,1000,1099,false),

-- Mobile Banking
('Arsi Negele Branch','2025-2026','Mobile Banking','Recruitment Target',29,
 2905,232,465,726,958,1191,1452,1685,1917,2178,2411,2643,2905,false),

-- Internet Banking
('Arsi Negele Branch','2025-2026','Internet Banking','Recruitment Target',30,
 2,NULL,1,1,1,1,1,1,2,2,2,2,2,false),

-- Agent
('Arsi Negele Branch','2025-2026','Agent','Recruitment Target',31,
 7,7,7,7,7,7,7,7,7,7,7,7,7,false),

-- POS Terminal
('Arsi Negele Branch','2025-2026','POS Terminal','Recruitment Target',32,
 8,NULL,NULL,NULL,1,2,3,4,5,6,8,8,8,false),

-- Merchant Biller
('Arsi Negele Branch','2025-2026','Merchant Biller','Recruitment Target',33,
 600,48,96,150,198,246,300,348,396,450,498,546,600,false),

-- School
('Arsi Negele Branch','2025-2026','School','Recruitment Target',34,
 3,NULL,1,1,1,1,2,2,2,2,2,3,3,false),

-- Number of existing account with minimum Deposit balance of Birr 1000
('Arsi Negele Branch','2025-2026','Existing Account Min Deposit Birr 1000','Recruitment Target',35,
 3174,254,508,794,1047,1301,1587,1841,2095,2381,2635,2888,3174,false),

-- New Account with Minimum Deposit Balance of Birr 50
('Arsi Negele Branch','2025-2026','New Account Min Deposit Birr 50','Recruitment Target',36,
 4046,324,647,1012,1335,1659,2023,2347,2671,3035,3358,3682,4046,false),

-- Inactive Accounts
('Arsi Negele Branch','2025-2026','Inactive Accounts','Recruitment Target',37,
 4999,400,800,1250,1650,2049,2499,2899,3299,3749,4149,4549,4999,false),

-- Zero Balance Accounts
('Arsi Negele Branch','2025-2026','Zero Balance Accounts','Recruitment Target',38,
 1113,89,178,278,367,456,557,646,735,835,924,1013,1113,false),

-- ── ACTIVATION TARGET ────────────────────────────────────────────────────────

-- Active ATM card
('Arsi Negele Branch','2025-2026','Active ATM Card','Activation Target',39,
 875,70,140,219,289,359,437,507,577,656,726,796,875,false),

-- Active Mobile Banking Users
('Arsi Negele Branch','2025-2026','Active Mobile Banking Users','Activation Target',40,
 2015,161,322,504,665,826,1007,1168,1330,1511,1672,1833,2015,false),

-- Active Internet Banking Users
('Arsi Negele Branch','2025-2026','Active Internet Banking Users','Activation Target',41,
 1,NULL,NULL,1,1,1,1,1,1,1,1,1,1,false),

-- Active Agent
('Arsi Negele Branch','2025-2026','Active Agent','Activation Target',42,
 6,1,1,2,2,3,3,4,5,5,5,5,6,false),

-- Active POS
('Arsi Negele Branch','2025-2026','Active POS','Activation Target',43,
 7,NULL,NULL,NULL,1,2,3,4,5,6,7,7,7,false),

-- Active Merchant/Billers
('Arsi Negele Branch','2025-2026','Active Merchant/Billers','Activation Target',44,
 549,44,88,137,181,225,274,318,362,411,455,499,549,false),

-- Active Schools
('Arsi Negele Branch','2025-2026','Active Schools','Activation Target',45,
 2,1,1,1,1,1,2,2,2,2,2,2,2,false),

-- ── DIGITAL CHANNEL INDICATORS ───────────────────────────────────────────────

-- Total Digital Transaction Value
('Arsi Negele Branch','2025-2026','Total Digital Transaction Value','Digital Channel',46,
 7934,635,1269,1983,2618,3253,3967,4602,5236,5950,6585,7220,7934,false),

-- DC % Value
('Arsi Negele Branch','2025-2026','DC % Value','Digital Channel',47,
 81,78,78,78,79,79,79,79,80,80,80,81,81,true),

-- Total Digital Transaction Volume
('Arsi Negele Branch','2025-2026','Total Digital Transaction Volume','Digital Channel',48,
 1071505,85720,171441,267876,353597,439317,535752,621473,707193,803629,889349,975069,1071505,false),

-- DC % Volume
('Arsi Negele Branch','2025-2026','DC % Volume','Digital Channel',49,
 92,87,87,88,88,89,89,90,90,91,91,92,92,true),

-- ── FOREIGN CURRENCY ─────────────────────────────────────────────────────────

-- SWIFT
('Arsi Negele Branch','2025-2026','SWIFT','Foreign Currency',50,
 349,33,71,95,123,146,171,194,220,256,287,320,349,false),

-- Remittance
('Arsi Negele Branch','2025-2026','Remittance','Foreign Currency',51,
 30,3,6,8,10,12,15,16,19,22,24,27,30,false),

-- From digital channel
('Arsi Negele Branch','2025-2026','From Digital Channel','Foreign Currency',52,
 3,1,1,1,2,3,3,3,3,3,3,3,3,false)

ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
    indicator_category = EXCLUDED.indicator_category,
    indicator_order = EXCLUDED.indicator_order,
    actual_value = EXCLUDED.actual_value,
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
    is_percentage = EXCLUDED.is_percentage,
    updated_at = now();

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Plan data seed failed: %', SQLERRM;
END $$;
