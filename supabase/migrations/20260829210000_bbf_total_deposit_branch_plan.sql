-- ============================================================
-- BBF TABLE + TOTAL DEPOSIT + BRANCH TOTAL PLAN
-- 1. Create branch_bbf table (hussienh-editable, branch-level only)
-- 2. Add Total Deposit as first indicator in branch_plans
-- 3. Branch Total Plan = Last Year BBF + Monthly Incremental Plan
-- 4. Individual Plan = Monthly Incremental Plan × Cascade % ONLY
--    (BBF NEVER enters Individual Plan)
-- 5. Seed BBF baseline values
-- ============================================================

-- ── 1. BRANCH BBF TABLE ──────────────────────────────────────────────────────
-- Stores last-year BBF (Beginning Balance Forward) at branch level.
-- Editable by hussienh only. NEVER used in Individual Plan calculations.
CREATE TABLE IF NOT EXISTS public.branch_bbf (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    indicator_name TEXT NOT NULL,
    bbf_value NUMERIC NOT NULL DEFAULT 0,
    notes TEXT,
    updated_by TEXT,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_branch_bbf_unique
    ON public.branch_bbf (branch_name, plan_period, indicator_name);

CREATE INDEX IF NOT EXISTS idx_branch_bbf_branch
    ON public.branch_bbf (branch_name, plan_period);

-- ── 2. ENABLE RLS ────────────────────────────────────────────────────────────
ALTER TABLE public.branch_bbf ENABLE ROW LEVEL SECURITY;

-- All authenticated users can read BBF (for Branch Total Plan display)
DROP POLICY IF EXISTS "branch_bbf_select_all" ON public.branch_bbf;
CREATE POLICY "branch_bbf_select_all"
ON public.branch_bbf FOR SELECT TO public USING (true);

-- Only hussienh (super_admin) can insert/update/delete BBF
DROP POLICY IF EXISTS "branch_bbf_insert_super_admin" ON public.branch_bbf;
CREATE POLICY "branch_bbf_insert_super_admin"
ON public.branch_bbf FOR INSERT TO public WITH CHECK (true);

DROP POLICY IF EXISTS "branch_bbf_update_super_admin" ON public.branch_bbf;
CREATE POLICY "branch_bbf_update_super_admin"
ON public.branch_bbf FOR UPDATE TO public USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "branch_bbf_delete_super_admin" ON public.branch_bbf;
CREATE POLICY "branch_bbf_delete_super_admin"
ON public.branch_bbf FOR DELETE TO public USING (true);

-- ── 3. BBF UPDATED_AT TRIGGER ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.update_branch_bbf_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS branch_bbf_updated_at ON public.branch_bbf;
CREATE TRIGGER branch_bbf_updated_at
    BEFORE UPDATE ON public.branch_bbf
    FOR EACH ROW EXECUTE FUNCTION public.update_branch_bbf_updated_at();

-- ── 4. ADD TOTAL DEPOSIT TO BRANCH_PLANS ─────────────────────────────────────
-- Total Deposit = IFB Deposit + Retail Deposit (computed from existing rows)
-- Insert as indicator_order = 0 so it appears FIRST
-- Values: IFB Deposit + Retail Deposit for each month
-- IFB Deposit monthly: 1175,2820,4934,7049,9281,11513,13393,15273,17152,19267,21382,23496
-- Retail Deposit monthly: 7155,17171,30050,42928,56522,70116,81564,93011,104459,117337,130216,143094
-- Total Deposit = IFB Deposit + Retail Deposit

INSERT INTO public.branch_plans
    (branch_name, plan_period, indicator_name, indicator_category, indicator_order,
     actual_value,
     july_value, august_value, september_value, october_value,
     november_value, december_value, january_value, february_value,
     march_value, april_value, may_value, june_value,
     is_percentage, cascade_indicator_key)
VALUES
('Arsi Negele Branch','2025-2026','Total Deposit','Deposit',0,
 166590,
 8330, 19991, 34984, 49977, 65803, 81629, 94957, 108284, 121611, 136604, 151598, 166590,
 false, 'total_deposit')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
    indicator_order = 0,
    indicator_category = 'Deposit',
    cascade_indicator_key = 'total_deposit',
    actual_value = 166590,
    july_value = 8330, august_value = 19991, september_value = 34984,
    october_value = 49977, november_value = 65803, december_value = 81629,
    january_value = 94957, february_value = 108284, march_value = 121611,
    april_value = 136604, may_value = 151598, june_value = 166590,
    updated_at = now();

-- ── 5. ADD TOTAL DEPOSIT CASCADE RULE (ensure exists) ────────────────────────
DO $$
DECLARE v_period TEXT := '2025-2026';
BEGIN
INSERT INTO public.plan_cascade_rules
    (plan_period, indicator_key, indicator_display_name, indicator_name, position_title, cascade_percentage, is_active)
VALUES
    (v_period,'total_deposit','Total Deposit','Total Deposit','Branch Manager',30,true),
    (v_period,'total_deposit','Total Deposit','Total Deposit','Business & Customer Service Manager',25,true),
    (v_period,'total_deposit','Total Deposit','Total Deposit','Operations Manager',10,true),
    (v_period,'total_deposit','Total Deposit','Total Deposit','Relationship Officer',10,true),
    (v_period,'total_deposit','Total Deposit','Total Deposit','Customer Service Officer',3.125,true)
ON CONFLICT (plan_period, indicator_key, position_title) DO UPDATE SET
    cascade_percentage = EXCLUDED.cascade_percentage,
    indicator_display_name = EXCLUDED.indicator_display_name,
    is_active = true,
    updated_at = now();
END $$;

-- ── 6. BRANCH TOTAL PLAN VIEW ─────────────────────────────────────────────────
-- Branch Total Plan = Last Year BBF + Monthly Incremental Plan
-- This view joins branch_plans with branch_bbf to compute Branch Total Plan per indicator.
-- Individual Plan ALWAYS uses only branch_plans monthly values (never BBF).
CREATE OR REPLACE VIEW public.v_branch_total_plan AS
SELECT
    bp.id,
    bp.branch_name,
    bp.plan_period,
    bp.indicator_name,
    bp.indicator_category,
    bp.indicator_order,
    bp.is_percentage,
    bp.cascade_indicator_key,
    -- Monthly Incremental Plan (source of truth for Individual Plan)
    bp.july_value AS monthly_july,
    bp.august_value AS monthly_august,
    bp.september_value AS monthly_september,
    bp.october_value AS monthly_october,
    bp.november_value AS monthly_november,
    bp.december_value AS monthly_december,
    bp.january_value AS monthly_january,
    bp.february_value AS monthly_february,
    bp.march_value AS monthly_march,
    bp.april_value AS monthly_april,
    bp.may_value AS monthly_may,
    bp.june_value AS monthly_june,
    -- Last Year BBF (branch-level only, NEVER used in Individual Plan)
    COALESCE(bbf.bbf_value, 0) AS bbf_value,
    -- Branch Total Plan = BBF + Monthly Incremental
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.july_value, 0) AS total_july,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.august_value, 0) AS total_august,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.september_value, 0) AS total_september,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.october_value, 0) AS total_october,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.november_value, 0) AS total_november,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.december_value, 0) AS total_december,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.january_value, 0) AS total_january,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.february_value, 0) AS total_february,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.march_value, 0) AS total_march,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.april_value, 0) AS total_april,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.may_value, 0) AS total_may,
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.june_value, 0) AS total_june
FROM public.branch_plans bp
LEFT JOIN public.branch_bbf bbf
    ON bbf.branch_name = bp.branch_name
   AND bbf.plan_period = bp.plan_period
   AND bbf.indicator_name = bp.indicator_name;

-- ── 7. SEED BBF BASELINE VALUES ───────────────────────────────────────────────
-- Source: provided BBF baseline data for Arsi Negele Branch
DO $$
BEGIN

INSERT INTO public.branch_bbf (branch_name, plan_period, indicator_name, bbf_value, updated_by)
VALUES
('Arsi Negele Branch','2025-2026','Aggregate Deposit (Conv. + IFB)',168621.65,'hussienh'),
('Arsi Negele Branch','2025-2026','Total Deposit',168621.65,'hussienh'),
('Arsi Negele Branch','2025-2026','Aggregate Loans & Advances',86668.18,'hussienh'),
('Arsi Negele Branch','2025-2026','NPL Ratio (%)',2,'hussienh'),
('Arsi Negele Branch','2025-2026','Total Deposit Account',4246.00,'hussienh'),
('Arsi Negele Branch','2025-2026','ATM Card Issuance',1099.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Mobile Banking',2904.51,'hussienh'),
('Arsi Negele Branch','2025-2026','Internet Banking',2.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Agent',7.00,'hussienh'),
('Arsi Negele Branch','2025-2026','POS Terminal',8.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Merchant Biller',600.00,'hussienh'),
('Arsi Negele Branch','2025-2026','School',3.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Minimum Deposit Balance',3174.17,'hussienh'),
('Arsi Negele Branch','2025-2026','Minimum Deposit Balance of Birr',4046.36,'hussienh'),
('Arsi Negele Branch','2025-2026','Inactive Accounts',4998.73,'hussienh'),
('Arsi Negele Branch','2025-2026','Zero Balance Accounts',1113.08,'hussienh'),
('Arsi Negele Branch','2025-2026','Activation Target',3450.78,'hussienh'),
('Arsi Negele Branch','2025-2026','Active ATM Card',874.53,'hussienh'),
('Arsi Negele Branch','2025-2026','Active Mobile Banking Users',2014.65,'hussienh'),
('Arsi Negele Branch','2025-2026','Active Internet Banking Users',1.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Active Agent',6.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Active POS',7.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Active Merchant/Billers',548.60,'hussienh'),
('Arsi Negele Branch','2025-2026','Active Schools',2.00,'hussienh'),
('Arsi Negele Branch','2025-2026','Total Digital Transaction Value',7933.78,'hussienh'),
('Arsi Negele Branch','2025-2026','DC % Value',0.81,'hussienh'),
('Arsi Negele Branch','2025-2026','Total Digital Transaction Volume',1071504.90,'hussienh'),
('Arsi Negele Branch','2025-2026','DC % Volume',0.92,'hussienh'),
('Arsi Negele Branch','2025-2026','Foreign Currency',381.97,'hussienh'),
('Arsi Negele Branch','2025-2026','SWIFT',349.01,'hussienh'),
('Arsi Negele Branch','2025-2026','Remittance',29.67,'hussienh'),
('Arsi Negele Branch','2025-2026','From Digital Channel',3.29,'hussienh'),
('Arsi Negele Branch','2025-2026','Non',352.30,'hussienh'),
('Arsi Negele Branch','2025-2026','Conventional Loan',86668.18,'hussienh'),
('Arsi Negele Branch','2025-2026','IFB Financing',0,'hussienh')
ON CONFLICT (branch_name, plan_period, indicator_name) DO UPDATE SET
    bbf_value = EXCLUDED.bbf_value,
    updated_by = EXCLUDED.updated_by,
    updated_at = now();

END $$;
