-- ============================================================
-- CSO DOCUMENT-DRIVEN CASCADING ENGINE
-- Adds:
--   1. document_plan_status view per branch/period
--   2. cso_cascade_tracking table for traceability
--   3. month column on uploaded_cascade_rows
--   4. source_document_status on plan_source_uploads
--   5. Helper function: get_active_cso_count(branch_name)
--   6. Helper function: get_document_plan_status(branch_name, plan_period)
-- ============================================================

-- ─── 1. Add month column to uploaded_cascade_rows ────────────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'applicable_month'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN applicable_month text;
  END IF;
END $$;

-- ─── 2. Add month column to plan_cascade_rules ───────────────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'applicable_month'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN applicable_month text;
  END IF;
END $$;

-- ─── 3. Add original_cso_percentage to uploaded_cascade_rows ─────────────────
-- Stores the raw uploaded CSO % before division
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'original_cso_percentage'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN original_cso_percentage numeric(8,4);
  END IF;
END $$;

-- ─── 4. Add original_cso_percentage to plan_cascade_rules ────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'original_cso_percentage'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN original_cso_percentage numeric(8,4);
  END IF;
END $$;

-- ─── 5. Add cso_count_at_calculation to plan_cascade_rules ───────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'cso_count_at_calculation'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN cso_count_at_calculation integer;
  END IF;
END $$;

-- ─── 6. CSO Cascade Tracking table ───────────────────────────────────────────
-- Stores full traceability for every CSO KPI calculation
CREATE TABLE IF NOT EXISTS public.cso_cascade_tracking (
  id                        uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  branch_name               text NOT NULL,
  plan_period               text NOT NULL,
  applicable_month          text,
  indicator_key             text NOT NULL,
  indicator_name            text NOT NULL,
  position_title            text NOT NULL DEFAULT 'Customer Service Officer',
  source_upload_id          uuid REFERENCES public.plan_source_uploads(id) ON DELETE SET NULL,
  source_document_name      text,
  original_cso_percentage   numeric(8,4) NOT NULL,
  active_cso_count          integer NOT NULL,
  calculated_individual_pct numeric(10,6) NOT NULL,
  branch_plan_number        numeric(18,4),
  employee_username         text,
  generated_kpi_value       numeric(18,4),
  status                    text NOT NULL DEFAULT 'active',
  zero_cso_error            boolean NOT NULL DEFAULT false,
  missing_data_error        boolean NOT NULL DEFAULT false,
  error_message             text,
  created_at                timestamptz DEFAULT now(),
  updated_at                timestamptz DEFAULT now()
);

-- ─── 7. Document Plan Status table ───────────────────────────────────────────
-- Tracks the current status of plan documents per branch/period
CREATE TABLE IF NOT EXISTS public.document_plan_status (
  id                        uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  branch_name               text NOT NULL,
  plan_period               text NOT NULL,
  has_financial_plan        boolean NOT NULL DEFAULT false,
  has_cascading_guidelines  boolean NOT NULL DEFAULT false,
  plan_status               text NOT NULL DEFAULT 'NO_DATA',
  -- PLAN_ACTIVE | PLAN_INCOMPLETE | NO_DATA
  financial_plan_upload_id  uuid REFERENCES public.plan_source_uploads(id) ON DELETE SET NULL,
  cascading_upload_id       uuid REFERENCES public.plan_source_uploads(id) ON DELETE SET NULL,
  last_calculated_at        timestamptz,
  last_recalculated_by      text,
  created_at                timestamptz DEFAULT now(),
  updated_at                timestamptz DEFAULT now(),
  UNIQUE(branch_name, plan_period)
);

-- ─── 8. RLS for new tables ────────────────────────────────────────────────────
ALTER TABLE public.cso_cascade_tracking ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.document_plan_status ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'cso_cascade_tracking' AND policyname = 'cso_cascade_tracking_all'
  ) THEN
    CREATE POLICY cso_cascade_tracking_all
      ON public.cso_cascade_tracking FOR ALL TO anon, authenticated
      USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'document_plan_status' AND policyname = 'document_plan_status_all'
  ) THEN
    CREATE POLICY document_plan_status_all
      ON public.document_plan_status FOR ALL TO anon, authenticated
      USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── 9. Function: get_active_cso_count ───────────────────────────────────────
-- Returns the count of active Customer Service Officers in a branch
CREATE OR REPLACE FUNCTION public.get_active_cso_count(p_branch_name text)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT COUNT(*)::integer
  FROM public.staff_users
  WHERE is_active = true
    AND branch ILIKE p_branch_name
    AND (
      LOWER(TRIM(position)) LIKE '%customer service officer%'
      OR LOWER(TRIM(position)) = 'cso'
      OR LOWER(TRIM(role)) LIKE '%customer service officer%'
    );
$$;

-- ─── 10. Function: get_document_plan_status ──────────────────────────────────
-- Returns the current plan status for a branch/period based on active uploads
CREATE OR REPLACE FUNCTION public.get_document_plan_status(
  p_branch_name text,
  p_plan_period text
)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
  SELECT
    CASE
      WHEN COUNT(*) FILTER (
        WHERE upload_type IN ('financial_nonfinancial_plan','annual_branch_plan','non_financial_plan')
          AND is_active = true
      ) > 0
      AND COUNT(*) FILTER (
        WHERE upload_type = 'position_cascading_point'
          AND is_active = true
      ) > 0
      THEN 'PLAN_ACTIVE'
      WHEN COUNT(*) FILTER (WHERE is_active = true) > 0
      THEN 'PLAN_INCOMPLETE'
      ELSE 'NO_DATA'
    END
  FROM public.plan_source_uploads
  WHERE branch_name ILIKE p_branch_name
    AND plan_period = p_plan_period;
$$;

-- ─── 11. Indexes ─────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_cso_cascade_tracking_branch
  ON public.cso_cascade_tracking(branch_name, plan_period);

CREATE INDEX IF NOT EXISTS idx_cso_cascade_tracking_employee
  ON public.cso_cascade_tracking(employee_username, plan_period);

CREATE INDEX IF NOT EXISTS idx_document_plan_status_branch
  ON public.document_plan_status(branch_name, plan_period);

CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_month
  ON public.uploaded_cascade_rows(branch_name, plan_period, applicable_month, is_active);

CREATE INDEX IF NOT EXISTS idx_plan_cascade_rules_month
  ON public.plan_cascade_rules(branch_name, plan_period, applicable_month, is_active);
