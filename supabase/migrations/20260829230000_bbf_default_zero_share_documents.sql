-- Migration: BBF default 0, hussienh-only RLS, shared_plan_documents table
-- Timestamp: 20260829230000

-- 1. Ensure branch_bbf.bbf_value defaults to 0 (not NULL)
ALTER TABLE IF EXISTS public.branch_bbf
  ALTER COLUMN bbf_value SET DEFAULT 0;

-- Update any existing NULL bbf_value rows to 0
UPDATE public.branch_bbf SET bbf_value = 0 WHERE bbf_value IS NULL;

-- 2. Ensure RLS is enabled on branch_bbf
ALTER TABLE public.branch_bbf ENABLE ROW LEVEL SECURITY;

-- Drop existing policies to recreate cleanly
DROP POLICY IF EXISTS "hussienh_bbf_write" ON public.branch_bbf;
DROP POLICY IF EXISTS "branch_bbf_read_all" ON public.branch_bbf;
DROP POLICY IF EXISTS "branch_bbf_write_hussienh" ON public.branch_bbf;

-- Read: all authenticated users can read BBF
CREATE POLICY "branch_bbf_read_all" ON public.branch_bbf
  FOR SELECT
  USING (auth.role() = 'authenticated');

-- Write (INSERT/UPDATE/DELETE): only hussienh
CREATE POLICY "branch_bbf_write_hussienh" ON public.branch_bbf
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND LOWER(su.username) = 'hussienh'
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND LOWER(su.username) = 'hussienh'
    )
  );

-- 3. Create shared_plan_documents table for hussienh → employee sharing
CREATE TABLE IF NOT EXISTS public.shared_plan_documents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  shared_by       text NOT NULL DEFAULT 'hussienh',
  document_type   text NOT NULL, -- 'branch_plan' | 'individual_plan' | 'pdf' | 'png'
  branch_name     text NOT NULL DEFAULT 'Arsi Negele Branch',
  plan_period     text NOT NULL,
  month           text,
  file_path       text NOT NULL,  -- path in Supabase Storage
  file_name       text NOT NULL,
  mime_type       text NOT NULL DEFAULT 'application/pdf',
  file_size       bigint,
  shared_with     text[] NOT NULL DEFAULT '{}', -- array of employee usernames
  notes           text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  expires_at      timestamptz
);

-- Enable RLS
ALTER TABLE public.shared_plan_documents ENABLE ROW LEVEL SECURITY;

-- hussienh can do everything
DROP POLICY IF EXISTS "shared_docs_hussienh_all" ON public.shared_plan_documents;
CREATE POLICY "shared_docs_hussienh_all" ON public.shared_plan_documents
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND LOWER(su.username) = 'hussienh'
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND LOWER(su.username) = 'hussienh'
    )
  );

-- Employees can read documents shared with them
DROP POLICY IF EXISTS "shared_docs_employee_read" ON public.shared_plan_documents;
CREATE POLICY "shared_docs_employee_read" ON public.shared_plan_documents
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND su.username = ANY(shared_plan_documents.shared_with)
    )
  );

-- 4. Create storage bucket for shared plan exports (if not exists)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'shared-plan-exports',
  'shared-plan-exports',
  false,
  52428800, -- 50MB
  ARRAY['application/pdf', 'image/png', 'image/jpeg', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']
)
ON CONFLICT (id) DO NOTHING;

-- Storage RLS: hussienh can upload
DROP POLICY IF EXISTS "shared_exports_hussienh_upload" ON storage.objects;
CREATE POLICY "shared_exports_hussienh_upload" ON storage.objects
  FOR INSERT
  WITH CHECK (
    bucket_id = 'shared-plan-exports'
    AND EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND LOWER(su.username) = 'hussienh'
    )
  );

-- Storage RLS: employees can read files shared with them
DROP POLICY IF EXISTS "shared_exports_employee_read" ON storage.objects;
CREATE POLICY "shared_exports_employee_read" ON storage.objects
  FOR SELECT
  USING (
    bucket_id = 'shared-plan-exports'
    AND EXISTS (
      SELECT 1 FROM public.shared_plan_documents spd
      JOIN public.staff_users su ON su.username = ANY(spd.shared_with)
      WHERE su.id::text = auth.uid()::text
        AND spd.file_path = storage.objects.name
    )
  );

-- Storage RLS: hussienh can read all
DROP POLICY IF EXISTS "shared_exports_hussienh_read" ON storage.objects;
CREATE POLICY "shared_exports_hussienh_read" ON storage.objects
  FOR SELECT
  USING (
    bucket_id = 'shared-plan-exports'
    AND EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = auth.uid()::text
        AND LOWER(su.username) = 'hussienh'
    )
  );
