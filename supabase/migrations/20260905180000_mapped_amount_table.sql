-- Migration: mapped_amount_table
-- Stores the "Mapped Amount" values entered by managers in the Plan Dashboard
-- per branch, indicator, and month. Used for real-time Total = Mapped Amount + Plan.

CREATE TABLE IF NOT EXISTS public.plan_mapped_amounts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    branch_name TEXT NOT NULL,
    plan_period TEXT NOT NULL DEFAULT '2026/2027',
    month_name TEXT NOT NULL,
    indicator_key TEXT NOT NULL,
    mapped_amount NUMERIC(18, 2) NOT NULL DEFAULT 0,
    updated_by TEXT,
    updated_at TIMESTAMPTZ DEFAULT now(),
    created_at TIMESTAMPTZ DEFAULT now()
);

-- Unique constraint: one mapped amount per branch + period + month + indicator
CREATE UNIQUE INDEX IF NOT EXISTS idx_plan_mapped_amounts_unique
    ON public.plan_mapped_amounts (branch_name, plan_period, month_name, indicator_key);

CREATE INDEX IF NOT EXISTS idx_plan_mapped_amounts_branch_month
    ON public.plan_mapped_amounts (branch_name, plan_period, month_name);

ALTER TABLE public.plan_mapped_amounts ENABLE ROW LEVEL SECURITY;

-- Open access policy (same pattern as other plan tables in this app)
DROP POLICY IF EXISTS "plan_mapped_amounts_open_access" ON public.plan_mapped_amounts;
CREATE POLICY "plan_mapped_amounts_open_access"
    ON public.plan_mapped_amounts
    FOR ALL
    TO public
    USING (true)
    WITH CHECK (true);
