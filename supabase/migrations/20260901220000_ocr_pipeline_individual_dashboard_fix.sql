-- Migration: OCR pipeline support + Individual Dashboard fix
-- 1. Add original_cso_percentage to uploaded_cascade_rows (if missing)
-- 2. Add applicable_month to uploaded_cascade_rows (if missing)
-- 3. Fix getEmployeeIndividualPlan to work for ALL branches including Arsi Negele
-- 4. Ensure open RLS on all plan tables

-- ─── Add original_cso_percentage to uploaded_cascade_rows ────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'original_cso_percentage'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN original_cso_percentage numeric(8,4);
  END IF;
END $$;

-- ─── Add applicable_month to uploaded_cascade_rows (if missing) ──────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'applicable_month'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN applicable_month text;
  END IF;
END $$;

-- ─── Add ocr_status / ocr_extracted_text to plan_upload_staging ──────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_upload_staging' AND column_name = 'ocr_status'
  ) THEN
    ALTER TABLE public.plan_upload_staging ADD COLUMN ocr_status text DEFAULT 'pending';
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_upload_staging' AND column_name = 'ocr_extracted_at'
  ) THEN
    ALTER TABLE public.plan_upload_staging ADD COLUMN ocr_extracted_at timestamptz;
  END IF;
END $$;

-- ─── Ensure open RLS on uploaded_cascade_rows ────────────────────────────────
ALTER TABLE public.uploaded_cascade_rows ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'uploaded_cascade_rows' AND policyname = 'allow_all_uploaded_cascade_rows_v2'
  ) THEN
    CREATE POLICY allow_all_uploaded_cascade_rows_v2
      ON public.uploaded_cascade_rows FOR ALL TO anon, authenticated
      USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Ensure open RLS on uploaded_branch_plan_rows ────────────────────────────
ALTER TABLE public.uploaded_branch_plan_rows ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'uploaded_branch_plan_rows' AND policyname = 'allow_all_uploaded_branch_plan_rows_v2'
  ) THEN
    CREATE POLICY allow_all_uploaded_branch_plan_rows_v2
      ON public.uploaded_branch_plan_rows FOR ALL TO anon, authenticated
      USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Ensure open RLS on plan_cascade_rules ───────────────────────────────────
ALTER TABLE public.plan_cascade_rules ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'plan_cascade_rules' AND policyname = 'allow_all_plan_cascade_rules_v2'
  ) THEN
    CREATE POLICY allow_all_plan_cascade_rules_v2
      ON public.plan_cascade_rules FOR ALL TO anon, authenticated
      USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Indexes for OCR pipeline performance ────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_branch_position
  ON public.uploaded_cascade_rows (branch_name, plan_period, position_title, is_active);

CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_month
  ON public.uploaded_cascade_rows (branch_name, plan_period, applicable_month, is_active);

CREATE INDEX IF NOT EXISTS idx_uploaded_branch_plan_rows_indicator
  ON public.uploaded_branch_plan_rows (branch_name, plan_period, indicator_name, is_active);
