-- ─── CANONICAL DEPOSIT NORMALIZATION ────────────────────────────────────────
-- Treat "Deposit", "Deposit Mobilization", and "Total Deposit" as the same
-- canonical DEPOSIT indicator. All three are normalized to cascade_indicator_key
-- = 'deposit' in the database so the matching engine finds them regardless of
-- which label the uploaded document used.
--
-- IMPORTANT: Incremental Deposit, IFB Deposit, Deposit Growth remain SEPARATE.
-- ─────────────────────────────────────────────────────────────────────────────

-- Helper: returns TRUE for any canonical deposit alias name
CREATE OR REPLACE FUNCTION is_canonical_deposit_name(ind_name TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT lower(trim(ind_name)) = ANY(ARRAY[
    'deposit',
    'deposit mobilization',
    'deposit mobilisation',
    'total deposit',
    'total deposits',
    'total deposit amount',
    'total deposit balance',
    'total deposit target',
    'deposit amount',
    'deposit target',
    'deposit mobilization target',
    'deposit mobilisation target'
  ]);
$$;

-- ─── Fix uploaded_branch_plan_rows ───────────────────────────────────────────
-- Rows where indicator_name is a canonical deposit alias but cascade_indicator_key
-- is 'total_deposit' (old key) or NULL → normalize to 'deposit'
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'uploaded_branch_plan_rows'
  ) THEN
    UPDATE public.uploaded_branch_plan_rows
    SET cascade_indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND (cascade_indicator_key IS NULL
           OR cascade_indicator_key = 'total_deposit'
           OR cascade_indicator_key = 'deposit_mobilization');
  END IF;
END $$;

-- ─── Fix branch_plans ────────────────────────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'branch_plans'
  ) THEN
    UPDATE public.branch_plans
    SET cascade_indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND (cascade_indicator_key IS NULL
           OR cascade_indicator_key = 'total_deposit'
           OR cascade_indicator_key = 'deposit_mobilization');
  END IF;
END $$;

-- ─── Fix uploaded_cascade_rows ───────────────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'uploaded_cascade_rows'
  ) THEN
    UPDATE public.uploaded_cascade_rows
    SET indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND (indicator_key IS NULL
           OR indicator_key = 'total_deposit'
           OR indicator_key = 'deposit_mobilization');
  END IF;
END $$;

-- ─── Fix plan_cascade_rules ──────────────────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'plan_cascade_rules'
  ) THEN
    UPDATE public.plan_cascade_rules
    SET indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND (indicator_key IS NULL
           OR indicator_key = 'total_deposit'
           OR indicator_key = 'deposit_mobilization');
  END IF;
END $$;

-- ─── Fix individual_plan_kpis / individual_kpis ──────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'individual_plan_kpis'
  ) THEN
    UPDATE public.individual_plan_kpis
    SET indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND (indicator_key IS NULL
           OR indicator_key = 'total_deposit'
           OR indicator_key = 'deposit_mobilization');
  END IF;
END $$;

-- ─── Fix plan_indicator_mappings ─────────────────────────────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'plan_indicator_mappings'
  ) THEN
    UPDATE public.plan_indicator_mappings
    SET cascade_indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(branch_plan_indicator_name)
      AND (cascade_indicator_key IS NULL
           OR cascade_indicator_key = 'total_deposit'
           OR cascade_indicator_key = 'deposit_mobilization');

    UPDATE public.plan_indicator_mappings
    SET kpi_indicator_key = 'deposit'
    WHERE is_canonical_deposit_name(kpi_indicator_name)
      AND (kpi_indicator_key IS NULL
           OR kpi_indicator_key = 'total_deposit'
           OR kpi_indicator_key = 'deposit_mobilization');
  END IF;
END $$;

-- ─── Ensure display label is consistent ──────────────────────────────────────
-- Where indicator_name is a canonical deposit alias, normalize the display
-- name to "Deposit" for consistency in Branch Plan and Individual Plan views.
-- The source_indicator column (if present) retains the original label.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'branch_plans'
  ) THEN
    -- Add source_indicator column if it doesn't exist (for audit traceability)
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'branch_plans'
        AND column_name = 'source_indicator'
    ) THEN
      ALTER TABLE public.branch_plans ADD COLUMN source_indicator TEXT;
    END IF;

    -- Preserve original name in source_indicator before normalizing display name
    UPDATE public.branch_plans
    SET source_indicator = COALESCE(source_indicator, indicator_name),
        indicator_name = 'Deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND indicator_name != 'Deposit';
  END IF;
END $$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'uploaded_branch_plan_rows'
  ) THEN
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'uploaded_branch_plan_rows'
        AND column_name = 'source_indicator'
    ) THEN
      ALTER TABLE public.uploaded_branch_plan_rows ADD COLUMN source_indicator TEXT;
    END IF;

    UPDATE public.uploaded_branch_plan_rows
    SET source_indicator = COALESCE(source_indicator, indicator_name),
        indicator_name = 'Deposit'
    WHERE is_canonical_deposit_name(indicator_name)
      AND indicator_name != 'Deposit';
  END IF;
END $$;
