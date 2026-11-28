-- Fix: Individual Dashboard must read from uploaded documents, not manual config.
-- This migration ensures:
-- 1. plan_cascade_rules RLS allows reading by branch employees
-- 2. uploaded_cascade_rows and uploaded_branch_plan_rows are readable
-- 3. A helper function to get document-driven individual plan data

-- ─── Ensure plan_cascade_rules is readable by all authenticated users ─────────
ALTER TABLE public.plan_cascade_rules ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'plan_cascade_rules' AND policyname = 'allow_read_plan_cascade_rules'
  ) THEN
    CREATE POLICY allow_read_plan_cascade_rules
    ON public.plan_cascade_rules FOR SELECT TO anon, authenticated USING (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'plan_cascade_rules' AND policyname = 'allow_write_plan_cascade_rules'
  ) THEN
    CREATE POLICY allow_write_plan_cascade_rules
    ON public.plan_cascade_rules FOR ALL TO anon, authenticated USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Ensure uploaded_cascade_rows is readable ────────────────────────────────
ALTER TABLE public.uploaded_cascade_rows ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'uploaded_cascade_rows' AND policyname = 'allow_all_uploaded_cascade_rows'
  ) THEN
    CREATE POLICY allow_all_uploaded_cascade_rows
    ON public.uploaded_cascade_rows FOR ALL TO anon, authenticated USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Ensure uploaded_branch_plan_rows is readable ────────────────────────────
ALTER TABLE public.uploaded_branch_plan_rows ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'uploaded_branch_plan_rows' AND policyname = 'allow_all_uploaded_branch_plan_rows'
  ) THEN
    CREATE POLICY allow_all_uploaded_branch_plan_rows
    ON public.uploaded_branch_plan_rows FOR ALL TO anon, authenticated USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Add applicable_month to uploaded_cascade_rows if missing ────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'applicable_month'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN applicable_month text;
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'original_cso_percentage'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN original_cso_percentage numeric;
  END IF;
END $$;

-- ─── Helper function: get active CSO count for a branch ──────────────────────
CREATE OR REPLACE FUNCTION public.get_active_cso_count(p_branch_name text)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_count integer;
BEGIN
  SELECT COUNT(*)
  INTO v_count
  FROM public.staff_users
  WHERE branch = p_branch_name
    AND is_active = true
    AND (
      LOWER(TRIM(position)) = 'cso'
      OR LOWER(TRIM(position)) LIKE '%customer service officer%'
    );
  RETURN COALESCE(v_count, 0);
END;
$$;

-- ─── Helper function: get document-driven cascade rows for a branch/position ──
CREATE OR REPLACE FUNCTION public.get_document_cascade_for_position(
  p_branch_name text,
  p_plan_period text,
  p_position_title text
)
RETURNS TABLE (
  indicator_key text,
  indicator_name text,
  indicator_display_name text,
  position_title text,
  cascade_percentage numeric,
  original_cso_percentage numeric,
  applicable_month text
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  RETURN QUERY
  SELECT
    ucr.indicator_key,
    ucr.indicator_name,
    ucr.indicator_display_name,
    ucr.position_title,
    ucr.cascade_percentage,
    ucr.original_cso_percentage,
    ucr.applicable_month
  FROM public.uploaded_cascade_rows ucr
  WHERE ucr.branch_name = p_branch_name
    AND ucr.plan_period = p_plan_period
    AND ucr.is_active = true
    AND (
      LOWER(TRIM(ucr.position_title)) = LOWER(TRIM(p_position_title))
      OR (
        (LOWER(TRIM(p_position_title)) IN ('cso', 'customer service officer', 'customer service officers'))
        AND LOWER(TRIM(ucr.position_title)) IN ('cso', 'customer service officer', 'customer service officers')
      )
    );
END;
$$;

-- ─── Indexes for performance ──────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_branch_period_active
  ON public.uploaded_cascade_rows (branch_name, plan_period, is_active);

CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_position
  ON public.uploaded_cascade_rows (position_title);

CREATE INDEX IF NOT EXISTS idx_uploaded_branch_plan_rows_branch_period_active
  ON public.uploaded_branch_plan_rows (branch_name, plan_period, is_active);

CREATE INDEX IF NOT EXISTS idx_plan_cascade_rules_branch_period_active
  ON public.plan_cascade_rules (branch_name, plan_period, is_active);
