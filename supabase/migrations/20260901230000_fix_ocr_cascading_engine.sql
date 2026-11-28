-- Migration: Fix OCR cascading engine — ensure all required columns exist
-- and add helper functions for robust indicator/position matching

-- ─── Add updated_at to uploaded_cascade_rows (if missing) ────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'updated_at'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN updated_at timestamptz DEFAULT now();
  END IF;
END $$;

-- ─── Add updated_at to uploaded_branch_plan_rows (if missing) ────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_branch_plan_rows' AND column_name = 'updated_at'
  ) THEN
    ALTER TABLE public.uploaded_branch_plan_rows ADD COLUMN updated_at timestamptz DEFAULT now();
  END IF;
END $$;

-- ─── Add ocr_failed flag to plan_upload_staging ───────────────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_upload_staging' AND column_name = 'ocr_failed'
  ) THEN
    ALTER TABLE public.plan_upload_staging ADD COLUMN ocr_failed boolean DEFAULT false;
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_upload_staging' AND column_name = 'ocr_error_message'
  ) THEN
    ALTER TABLE public.plan_upload_staging ADD COLUMN ocr_error_message text;
  END IF;
END $$;

-- ─── Add indicator_name_normalized to uploaded_cascade_rows ──────────────────
-- Stores a normalized version of indicator_name for robust matching
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_cascade_rows' AND column_name = 'indicator_name_normalized'
  ) THEN
    ALTER TABLE public.uploaded_cascade_rows ADD COLUMN indicator_name_normalized text;
  END IF;
END $$;

-- ─── Add indicator_name_normalized to uploaded_branch_plan_rows ──────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'uploaded_branch_plan_rows' AND column_name = 'indicator_name_normalized'
  ) THEN
    ALTER TABLE public.uploaded_branch_plan_rows ADD COLUMN indicator_name_normalized text;
  END IF;
END $$;

-- ─── Normalize existing indicator names ──────────────────────────────────────
UPDATE public.uploaded_cascade_rows
SET indicator_name_normalized = lower(trim(regexp_replace(indicator_name, '\s+', ' ', 'g')))
WHERE indicator_name_normalized IS NULL AND indicator_name IS NOT NULL;

UPDATE public.uploaded_branch_plan_rows
SET indicator_name_normalized = lower(trim(regexp_replace(indicator_name, '\s+', ' ', 'g')))
WHERE indicator_name_normalized IS NULL AND indicator_name IS NOT NULL;

-- ─── Function: normalize_indicator_name ──────────────────────────────────────
CREATE OR REPLACE FUNCTION public.normalize_indicator_name(raw_name text)
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT lower(trim(regexp_replace(coalesce(raw_name, ''), '\s+', ' ', 'g')));
$$;

-- ─── Function: normalize_position_name ───────────────────────────────────────
CREATE OR REPLACE FUNCTION public.normalize_position_name(raw_pos text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  p text;
BEGIN
  p := lower(trim(coalesce(raw_pos, '')));
  IF p = 'cso' OR p LIKE '%customer service officer%' THEN
    RETURN 'customer service officer';
  END IF;
  IF p = 'bm' OR p LIKE '%branch manager%' THEN
    RETURN 'branch manager';
  END IF;
  IF p = 'om' OR p LIKE '%operations manager%' THEN
    RETURN 'operations manager';
  END IF;
  IF p = 'ro' OR p LIKE '%relationship officer%' THEN
    RETURN 'relationship officer';
  END IF;
  IF p = 'bcsm' OR (p LIKE '%business%' AND p LIKE '%customer%') THEN
    RETURN 'business & customer service manager';
  END IF;
  RETURN p;
END;
$$;

-- ─── Function: get_active_cso_count (idempotent) ─────────────────────────────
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
  WHERE is_active = true
    AND lower(branch) = lower(p_branch_name)
    AND (
      lower(trim(position)) LIKE '%customer service officer%'
      OR lower(trim(position)) = 'cso'
      OR lower(trim(role)) LIKE '%customer service officer%'
    );
  RETURN COALESCE(v_count, 0);
END;
$$;

-- ─── Function: get_document_plan_status (idempotent) ─────────────────────────
CREATE OR REPLACE FUNCTION public.get_document_plan_status(
  p_branch_name text,
  p_plan_period text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_has_financial boolean := false;
  v_has_cascading boolean := false;
BEGIN
  SELECT
    bool_or(upload_type IN ('financial_nonfinancial_plan','annual_branch_plan','non_financial_plan')),
    bool_or(upload_type = 'position_cascading_point')
  INTO v_has_financial, v_has_cascading
  FROM public.plan_source_uploads
  WHERE lower(branch_name) = lower(p_branch_name)
    AND plan_period = p_plan_period
    AND is_active = true;

  IF v_has_financial AND v_has_cascading THEN
    RETURN 'PLAN_ACTIVE';
  ELSIF v_has_financial OR v_has_cascading THEN
    RETURN 'PLAN_INCOMPLETE';
  ELSE
    RETURN 'NO_DATA';
  END IF;
END;
$$;

-- ─── Indexes for performance ──────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_uploaded_cascade_rows_indicator_norm
  ON public.uploaded_cascade_rows (branch_name, plan_period, indicator_name_normalized, is_active);

CREATE INDEX IF NOT EXISTS idx_uploaded_branch_plan_rows_indicator_norm
  ON public.uploaded_branch_plan_rows (branch_name, plan_period, indicator_name_normalized, is_active);

CREATE INDEX IF NOT EXISTS idx_plan_source_uploads_branch_type
  ON public.plan_source_uploads (branch_name, plan_period, upload_type, is_active);

-- ─── Ensure plan_cascade_rules has branch_name column ────────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'branch_name'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN branch_name text;
  END IF;
END $$;

-- ─── Ensure plan_cascade_rules has original_cso_percentage column ─────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'original_cso_percentage'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN original_cso_percentage numeric(8,4);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'cso_count_at_calculation'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN cso_count_at_calculation integer;
  END IF;
END $$;

-- ─── Ensure plan_cascade_rules RLS is open ────────────────────────────────────
ALTER TABLE public.plan_cascade_rules ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'plan_cascade_rules' AND policyname = 'allow_all_plan_cascade_rules_v3'
  ) THEN
    CREATE POLICY allow_all_plan_cascade_rules_v3
      ON public.plan_cascade_rules FOR ALL TO anon, authenticated
      USING (true) WITH CHECK (true);
  END IF;
END $$;
