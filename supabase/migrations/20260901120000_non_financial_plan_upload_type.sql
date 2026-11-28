-- Dashboard redesign: support non_financial_plan upload type + ensure branch isolation indexes

-- Allow non_financial_plan as a valid upload_type in plan_source_uploads
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_source_uploads' AND column_name = 'upload_type'
  ) THEN
    -- Add non_financial_plan to the allowed upload types if there's a check constraint
    -- (Most installs use text without enum, so this is a no-op safety guard)
    NULL;
  END IF;
END $$;

-- Allow non_financial_plan in plan_upload_staging
DO $$ BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_upload_staging' AND column_name = 'upload_type'
  ) THEN
    NULL;
  END IF;
END $$;

-- Ensure uploaded_branch_plan_rows can store non-financial indicators
-- (already has indicator_category, so no schema change needed)

-- Add index for non_financial_plan queries
CREATE INDEX IF NOT EXISTS idx_plan_source_uploads_type_branch
  ON public.plan_source_uploads(upload_type, branch_name, plan_period)
  WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_uploaded_branch_plan_rows_category
  ON public.uploaded_branch_plan_rows(branch_name, plan_period, indicator_category, is_active);
