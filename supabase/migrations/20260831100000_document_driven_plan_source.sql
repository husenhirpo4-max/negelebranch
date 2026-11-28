-- Document-driven plan source: tables to store parsed document data
-- and support hussienh delete-all + document replacement flow

-- ─── uploaded_branch_plan_rows ────────────────────────────────────────────────
-- Stores parsed rows from the uploaded Branch Plan document.
-- These become the authoritative source for branch_plans after Save.
CREATE TABLE IF NOT EXISTS public.uploaded_branch_plan_rows (
  id                  uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  source_upload_id    uuid REFERENCES public.plan_source_uploads(id) ON DELETE CASCADE,
  branch_name         text NOT NULL,
  plan_period         text NOT NULL,
  indicator_name      text NOT NULL,
  indicator_category  text NOT NULL DEFAULT 'General',
  indicator_order     integer NOT NULL DEFAULT 99,
  is_percentage       boolean NOT NULL DEFAULT false,
  bbf_value           numeric(18,4) DEFAULT 0,
  july_value          numeric(18,4) DEFAULT 0,
  august_value        numeric(18,4) DEFAULT 0,
  september_value     numeric(18,4) DEFAULT 0,
  october_value       numeric(18,4) DEFAULT 0,
  november_value      numeric(18,4) DEFAULT 0,
  december_value      numeric(18,4) DEFAULT 0,
  january_value       numeric(18,4) DEFAULT 0,
  february_value      numeric(18,4) DEFAULT 0,
  march_value         numeric(18,4) DEFAULT 0,
  april_value         numeric(18,4) DEFAULT 0,
  may_value           numeric(18,4) DEFAULT 0,
  june_value          numeric(18,4) DEFAULT 0,
  annual_value        numeric(18,4) DEFAULT 0,
  cascade_indicator_key text,
  is_active           boolean NOT NULL DEFAULT true,
  parsed_at           timestamptz DEFAULT now(),
  created_at          timestamptz DEFAULT now()
);

-- ─── uploaded_cascade_rows ────────────────────────────────────────────────────
-- Stores parsed rows from the uploaded Cascading Point/Guideline document.
-- These become the authoritative source for plan_cascade_rules after Save.
CREATE TABLE IF NOT EXISTS public.uploaded_cascade_rows (
  id                  uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  source_upload_id    uuid REFERENCES public.plan_source_uploads(id) ON DELETE CASCADE,
  branch_name         text NOT NULL,
  plan_period         text NOT NULL,
  indicator_key       text NOT NULL,
  indicator_name      text NOT NULL,
  indicator_display_name text,
  position_title      text NOT NULL,
  cascade_percentage  numeric(8,4) DEFAULT 0,
  unit                text,
  notes               text,
  is_active           boolean NOT NULL DEFAULT true,
  parsed_at           timestamptz DEFAULT now(),
  created_at          timestamptz DEFAULT now()
);

-- ─── RLS: open policies (app-layer security) ─────────────────────────────────
ALTER TABLE public.uploaded_branch_plan_rows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.uploaded_cascade_rows ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'uploaded_branch_plan_rows' AND policyname = 'allow_all_uploaded_branch_plan_rows'
  ) THEN
    CREATE POLICY allow_all_uploaded_branch_plan_rows
      ON public.uploaded_branch_plan_rows FOR ALL TO anon, authenticated USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'uploaded_cascade_rows' AND policyname = 'allow_all_uploaded_cascade_rows'
  ) THEN
    CREATE POLICY allow_all_uploaded_cascade_rows
      ON public.uploaded_cascade_rows FOR ALL TO anon, authenticated USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ─── Add deleted_by / deleted_at / delete_reason to plan_source_uploads ──────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_source_uploads' AND column_name = 'deleted_by'
  ) THEN
    ALTER TABLE public.plan_source_uploads ADD COLUMN deleted_by text;
    ALTER TABLE public.plan_source_uploads ADD COLUMN deleted_at timestamptz;
    ALTER TABLE public.plan_source_uploads ADD COLUMN delete_reason text;
  END IF;
END $$;

-- ─── Add parsed_from_upload_id to branch_plans ───────────────────────────────
-- Tracks which upload was the source of truth for each branch_plans row
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'branch_plans' AND column_name = 'parsed_from_upload_id'
  ) THEN
    ALTER TABLE public.branch_plans ADD COLUMN parsed_from_upload_id uuid;
  END IF;
END $$;

-- ─── Add parsed_from_upload_id to plan_cascade_rules ─────────────────────────
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'plan_cascade_rules' AND column_name = 'parsed_from_upload_id'
  ) THEN
    ALTER TABLE public.plan_cascade_rules ADD COLUMN parsed_from_upload_id uuid;
  END IF;
END $$;
