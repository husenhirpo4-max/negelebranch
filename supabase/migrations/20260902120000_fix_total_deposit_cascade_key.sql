-- Migration: Fix Total Deposit cascade_indicator_key and indicator matching
-- Ensures Total Deposit is stored and matched as 'total_deposit' exclusively,
-- and is NOT confused with Incremental Deposit, Deposit Growth, IFB Deposit, etc.

-- ─── 1. Fix cascade_indicator_key in uploaded_branch_plan_rows ───────────────
-- Correct rows where "Total Deposit" was given the same key as other deposit variants

UPDATE public.uploaded_branch_plan_rows
SET cascade_indicator_key = 'total_deposit'
WHERE lower(trim(indicator_name)) IN (
  'total deposit',
  'total deposits',
  'total deposit amount',
  'total deposit balance',
  'total deposit target'
)
AND is_active = true;

-- Fix Incremental Deposit — must NOT share key with Total Deposit
UPDATE public.uploaded_branch_plan_rows
SET cascade_indicator_key = 'incremental_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%incremental deposit%'
  OR lower(trim(indicator_name)) = 'deposit growth'
  OR lower(trim(indicator_name)) = 'deposit increment'
)
AND is_active = true;

-- Fix IFB Deposit variants
UPDATE public.uploaded_branch_plan_rows
SET cascade_indicator_key = 'ifb_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%ifb deposit%'
  OR lower(trim(indicator_name)) LIKE '%ifb incremental%'
)
AND is_active = true;

-- ─── 2. Fix cascade_indicator_key in branch_plans ────────────────────────────

UPDATE public.branch_plans
SET cascade_indicator_key = 'total_deposit'
WHERE lower(trim(indicator_name)) IN (
  'total deposit',
  'total deposits',
  'total deposit amount',
  'total deposit balance',
  'total deposit target'
);

UPDATE public.branch_plans
SET cascade_indicator_key = 'incremental_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%incremental deposit%'
  OR lower(trim(indicator_name)) = 'deposit growth'
  OR lower(trim(indicator_name)) = 'deposit increment'
);

UPDATE public.branch_plans
SET cascade_indicator_key = 'ifb_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%ifb deposit%'
  OR lower(trim(indicator_name)) LIKE '%ifb incremental%'
);

-- ─── 3. Fix indicator_key in uploaded_cascade_rows ───────────────────────────
-- Ensure cascade rules for Total Deposit use the correct key

UPDATE public.uploaded_cascade_rows
SET indicator_key = 'total_deposit'
WHERE lower(trim(indicator_name)) IN (
  'total deposit',
  'total deposits',
  'total deposit amount',
  'total deposit balance',
  'total deposit target'
)
AND is_active = true;

UPDATE public.uploaded_cascade_rows
SET indicator_key = 'incremental_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%incremental deposit%'
  OR lower(trim(indicator_name)) = 'deposit growth'
  OR lower(trim(indicator_name)) = 'deposit increment'
)
AND is_active = true;

UPDATE public.uploaded_cascade_rows
SET indicator_key = 'ifb_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%ifb deposit%'
  OR lower(trim(indicator_name)) LIKE '%ifb incremental%'
)
AND is_active = true;

-- ─── 4. Fix indicator_key in plan_cascade_rules ──────────────────────────────

UPDATE public.plan_cascade_rules
SET indicator_key = 'total_deposit'
WHERE lower(trim(indicator_name)) IN (
  'total deposit',
  'total deposits',
  'total deposit amount',
  'total deposit balance',
  'total deposit target'
)
AND is_active = true;

UPDATE public.plan_cascade_rules
SET indicator_key = 'incremental_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%incremental deposit%'
  OR lower(trim(indicator_name)) = 'deposit growth'
  OR lower(trim(indicator_name)) = 'deposit increment'
)
AND is_active = true;

UPDATE public.plan_cascade_rules
SET indicator_key = 'ifb_deposit'
WHERE (
  lower(trim(indicator_name)) LIKE '%ifb deposit%'
  OR lower(trim(indicator_name)) LIKE '%ifb incremental%'
)
AND is_active = true;

-- ─── 5. Normalize indicator_name_normalized for existing rows ────────────────

UPDATE public.uploaded_branch_plan_rows
SET indicator_name_normalized = lower(trim(regexp_replace(indicator_name, '\s+', ' ', 'g')))
WHERE indicator_name IS NOT NULL;

UPDATE public.uploaded_cascade_rows
SET indicator_name_normalized = lower(trim(regexp_replace(indicator_name, '\s+', ' ', 'g')))
WHERE indicator_name IS NOT NULL;

-- ─── 6. Add index on cascade_indicator_key for faster lookups ────────────────

CREATE INDEX IF NOT EXISTS idx_uploaded_branch_plan_rows_cascade_key
  ON public.uploaded_branch_plan_rows (branch_name, plan_period, cascade_indicator_key, is_active);

CREATE INDEX IF NOT EXISTS idx_branch_plans_cascade_key
  ON public.branch_plans (branch_name, plan_period, cascade_indicator_key);

CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_indicator_key
  ON public.uploaded_cascade_rows (branch_name, plan_period, indicator_key, is_active);

-- ─── 7. Ensure branch_plans has cascade_indicator_key column ─────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'branch_plans' AND column_name = 'cascade_indicator_key'
  ) THEN
    ALTER TABLE public.branch_plans ADD COLUMN cascade_indicator_key text;
  END IF;
END $$;

-- ─── 8. Backfill cascade_indicator_key for all branch_plans rows ─────────────
-- For any rows that still have NULL cascade_indicator_key, derive it from indicator_name

UPDATE public.branch_plans
SET cascade_indicator_key = CASE
  WHEN lower(trim(indicator_name)) IN (
    'total deposit', 'total deposits', 'total deposit amount',
    'total deposit balance', 'total deposit target'
  ) THEN 'total_deposit'
  WHEN lower(trim(indicator_name)) LIKE '%incremental deposit%'
    OR lower(trim(indicator_name)) = 'deposit growth'
    OR lower(trim(indicator_name)) = 'deposit increment'
  THEN 'incremental_deposit'
  WHEN lower(trim(indicator_name)) LIKE '%ifb deposit%'
    OR lower(trim(indicator_name)) LIKE '%ifb incremental%'
  THEN 'ifb_deposit'
  WHEN lower(trim(indicator_name)) LIKE '%loan%'
    OR lower(trim(indicator_name)) LIKE '%financing%'
    OR lower(trim(indicator_name)) LIKE '%advance%'
  THEN 'loan_disbursement'
  WHEN lower(trim(indicator_name)) LIKE '%customer base%'
    OR lower(trim(indicator_name)) = 'customer'
  THEN 'customer_base'
  WHEN lower(trim(indicator_name)) LIKE '%mobile%'
    OR lower(trim(indicator_name)) LIKE '%a-birr%'
    OR lower(trim(indicator_name)) LIKE '%abirr%'
  THEN 'abirr_recruitment'
  WHEN lower(trim(indicator_name)) LIKE '%forex%'
    OR lower(trim(indicator_name)) LIKE '%foreign%'
  THEN 'forex'
  ELSE regexp_replace(
    regexp_replace(lower(trim(indicator_name)), '[^a-z0-9]+', '_', 'g'),
    '^_|_$', '', 'g'
  )
END
WHERE cascade_indicator_key IS NULL OR cascade_indicator_key = '';
