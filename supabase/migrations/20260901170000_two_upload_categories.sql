-- Two Upload Categories: Financial & Non-Financial Plan + Cascading Point / Guidelines
-- Consolidates annual_branch_plan + non_financial_plan into financial_nonfinancial_plan
-- Renames cascading point label to Cascading Point / Guidelines

-- ─── Add financial_nonfinancial_plan as a valid upload_type ──────────────────
-- plan_upload_staging: add new type if constraint exists
DO $$ BEGIN
  -- Drop existing check constraint if it exists (to allow new type)
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'plan_upload_staging'
      AND constraint_type = 'CHECK'
      AND constraint_name LIKE '%upload_type%'
  ) THEN
    ALTER TABLE public.plan_upload_staging
      DROP CONSTRAINT IF EXISTS plan_upload_staging_upload_type_check;
  END IF;
END $$;

DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'plan_source_uploads'
      AND constraint_type = 'CHECK'
      AND constraint_name LIKE '%upload_type%'
  ) THEN
    ALTER TABLE public.plan_source_uploads
      DROP CONSTRAINT IF EXISTS plan_source_uploads_upload_type_check;
  END IF;
END $$;

-- Add new check constraints that include financial_nonfinancial_plan
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'plan_upload_staging'
      AND constraint_name = 'plan_upload_staging_upload_type_check_v2'
  ) THEN
    ALTER TABLE public.plan_upload_staging
      ADD CONSTRAINT plan_upload_staging_upload_type_check_v2
      CHECK (upload_type IN (
        'annual_branch_plan',
        'non_financial_plan',
        'position_cascading_point',
        'financial_nonfinancial_plan'
      ));
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE table_name = 'plan_source_uploads'
      AND constraint_name = 'plan_source_uploads_upload_type_check_v2'
  ) THEN
    ALTER TABLE public.plan_source_uploads
      ADD CONSTRAINT plan_source_uploads_upload_type_check_v2
      CHECK (upload_type IN (
        'annual_branch_plan',
        'non_financial_plan',
        'position_cascading_point',
        'financial_nonfinancial_plan'
      ));
  END IF;
END $$;

-- ─── Index for the new upload type ───────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_plan_upload_staging_fnf_type
  ON public.plan_upload_staging (branch_name, plan_period, upload_type)
  WHERE upload_type = 'financial_nonfinancial_plan';

CREATE INDEX IF NOT EXISTS idx_plan_source_uploads_fnf_type
  ON public.plan_source_uploads (branch_name, plan_period, upload_type)
  WHERE upload_type = 'financial_nonfinancial_plan';

-- ─── Add display_label column to plan_source_uploads (optional metadata) ─────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_source_uploads' AND column_name = 'display_label'
  ) THEN
    ALTER TABLE public.plan_source_uploads ADD COLUMN display_label text;
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_upload_staging' AND column_name = 'display_label'
  ) THEN
    ALTER TABLE public.plan_upload_staging ADD COLUMN display_label text;
  END IF;
END $$;

-- ─── Backfill display_label for existing records ──────────────────────────────
UPDATE public.plan_source_uploads
  SET display_label = CASE
    WHEN upload_type = 'annual_branch_plan' THEN 'Financial & Non-Financial Plan'
    WHEN upload_type = 'non_financial_plan' THEN 'Financial & Non-Financial Plan'
    WHEN upload_type = 'financial_nonfinancial_plan' THEN 'Financial & Non-Financial Plan'
    WHEN upload_type = 'position_cascading_point' THEN 'Cascading Point / Guidelines'
    ELSE upload_type
  END
WHERE display_label IS NULL;

UPDATE public.plan_upload_staging
  SET display_label = CASE
    WHEN upload_type = 'annual_branch_plan' THEN 'Financial & Non-Financial Plan'
    WHEN upload_type = 'non_financial_plan' THEN 'Financial & Non-Financial Plan'
    WHEN upload_type = 'financial_nonfinancial_plan' THEN 'Financial & Non-Financial Plan'
    WHEN upload_type = 'position_cascading_point' THEN 'Cascading Point / Guidelines'
    ELSE upload_type
  END
WHERE display_label IS NULL;
