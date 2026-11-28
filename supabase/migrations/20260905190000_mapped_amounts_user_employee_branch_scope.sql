-- Migration: mapped_amounts_user_employee_branch_scope
-- Adds user_id, employee_id, and branch_id columns to plan_mapped_amounts
-- for isolated, per-entity data persistence.

-- Add user_id column if not exists
ALTER TABLE public.plan_mapped_amounts
    ADD COLUMN IF NOT EXISTS user_id TEXT,
    ADD COLUMN IF NOT EXISTS employee_id TEXT,
    ADD COLUMN IF NOT EXISTS branch_id TEXT;

-- Drop old unique index (branch_name only scope)
DROP INDEX IF EXISTS idx_plan_mapped_amounts_unique;

-- New unique constraint: scoped to user_id + employee_id + branch_id + period + month + indicator
-- Falls back gracefully: if user_id/employee_id/branch_id are NULL they are treated as '' for uniqueness
CREATE UNIQUE INDEX IF NOT EXISTS idx_plan_mapped_amounts_scoped_unique
    ON public.plan_mapped_amounts (
        COALESCE(user_id, ''),
        COALESCE(employee_id, ''),
        COALESCE(branch_id, branch_name),
        plan_period,
        month_name,
        indicator_key
    );

-- Keep the branch+month lookup index
CREATE INDEX IF NOT EXISTS idx_plan_mapped_amounts_user_branch_month
    ON public.plan_mapped_amounts (user_id, branch_name, plan_period, month_name);
