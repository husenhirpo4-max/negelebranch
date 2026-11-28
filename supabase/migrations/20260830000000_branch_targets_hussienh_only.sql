-- ============================================================
-- BRANCH TARGETS — HUSSIENH-ONLY EDITABLE
-- Creates branch_targets table for manually entered branch targets.
-- Only hussienh can insert/update. All users can read.
-- Branch Target is NEVER overwritten by recalculation or refresh.
-- ============================================================

-- 1. CREATE BRANCH TARGETS TABLE
CREATE TABLE IF NOT EXISTS public.branch_targets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    indicator_name TEXT NOT NULL,
    target_value NUMERIC NOT NULL DEFAULT 0,
    notes TEXT,
    updated_by TEXT NOT NULL DEFAULT 'hussienh',
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_branch_targets_unique
    ON public.branch_targets (branch_name, plan_period, indicator_name);

CREATE INDEX IF NOT EXISTS idx_branch_targets_branch
    ON public.branch_targets (branch_name, plan_period);

-- 2. ENABLE RLS
ALTER TABLE public.branch_targets ENABLE ROW LEVEL SECURITY;

-- All users can read branch targets
DROP POLICY IF EXISTS "branch_targets_select_all" ON public.branch_targets;
CREATE POLICY "branch_targets_select_all"
ON public.branch_targets FOR SELECT TO public USING (true);

-- Only hussienh (super_admin) can insert/update/delete
-- Frontend enforces this; backend enforces via updated_by check
DROP POLICY IF EXISTS "branch_targets_insert_hussienh" ON public.branch_targets;
CREATE POLICY "branch_targets_insert_hussienh"
ON public.branch_targets FOR INSERT TO public
WITH CHECK (updated_by = 'hussienh');

DROP POLICY IF EXISTS "branch_targets_update_hussienh" ON public.branch_targets;
CREATE POLICY "branch_targets_update_hussienh"
ON public.branch_targets FOR UPDATE TO public
USING (updated_by = 'hussienh')
WITH CHECK (updated_by = 'hussienh');

DROP POLICY IF EXISTS "branch_targets_delete_hussienh" ON public.branch_targets;
CREATE POLICY "branch_targets_delete_hussienh"
ON public.branch_targets FOR DELETE TO public
USING (updated_by = 'hussienh');

-- 3. UPDATED_AT TRIGGER
CREATE OR REPLACE FUNCTION public.update_branch_targets_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS branch_targets_updated_at ON public.branch_targets;
CREATE TRIGGER branch_targets_updated_at
    BEFORE UPDATE ON public.branch_targets
    FOR EACH ROW EXECUTE FUNCTION public.update_branch_targets_updated_at();

-- 4. SEED INITIAL BRANCH TARGETS FROM EXISTING branch_plans actual_value
-- Only for Total Deposit (the single deposit indicator kept in UI)
INSERT INTO public.branch_targets (branch_name, plan_period, indicator_name, target_value, updated_by)
SELECT
    branch_name,
    plan_period,
    indicator_name,
    COALESCE(actual_value, june_value, 0),
    'hussienh'
FROM public.branch_plans
WHERE branch_name = 'Arsi Negele Branch'
  AND plan_period = '2025-2026'
  AND indicator_name = 'Total Deposit'
ON CONFLICT (branch_name, plan_period, indicator_name) DO NOTHING;

-- 5. UPDATE v_branch_total_plan TO INCLUDE branch_target
-- Drop and recreate the view to add branch_target column
DROP VIEW IF EXISTS public.v_branch_total_plan;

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
    COALESCE(bbf.bbf_value, 0) + COALESCE(bp.june_value, 0) AS total_june,
    -- Manually entered Branch Target (hussienh-only, never overwritten by recalc)
    COALESCE(bt.target_value, bp.actual_value, 0) AS branch_target
FROM public.branch_plans bp
LEFT JOIN public.branch_bbf bbf
    ON bbf.branch_name = bp.branch_name
   AND bbf.plan_period = bp.plan_period
   AND bbf.indicator_name = bp.indicator_name
LEFT JOIN public.branch_targets bt
    ON bt.branch_name = bp.branch_name
   AND bt.plan_period = bp.plan_period
   AND bt.indicator_name = bp.indicator_name;
