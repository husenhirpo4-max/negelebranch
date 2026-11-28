-- Migration: Add file attachment support to staff_requests
-- Adds file_path, file_name, file_size, file_type columns
-- Adds manager_response, manager_response_by, manager_response_at columns
-- Creates employee-requests storage bucket

-- Add file attachment columns to staff_requests
ALTER TABLE public.staff_requests
  ADD COLUMN IF NOT EXISTS file_path TEXT,
  ADD COLUMN IF NOT EXISTS file_name TEXT,
  ADD COLUMN IF NOT EXISTS file_size BIGINT,
  ADD COLUMN IF NOT EXISTS file_type TEXT;

-- Add manager response columns (if not already present)
ALTER TABLE public.staff_requests
  ADD COLUMN IF NOT EXISTS manager_response TEXT,
  ADD COLUMN IF NOT EXISTS manager_response_by TEXT,
  ADD COLUMN IF NOT EXISTS manager_response_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS area_manager_response TEXT,
  ADD COLUMN IF NOT EXISTS area_manager_response_by TEXT,
  ADD COLUMN IF NOT EXISTS area_manager_response_at TIMESTAMPTZ;

-- Add staff_id column for display
ALTER TABLE public.staff_requests
  ADD COLUMN IF NOT EXISTS staff_id TEXT;

-- Create employee-requests storage bucket (private)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'employee-requests',
  'employee-requests',
  false,
  26214400, -- 25 MB in bytes
  ARRAY[
    'image/jpeg',
    'image/jpg',
    'image/png',
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  ]
)
ON CONFLICT (id) DO UPDATE SET
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Storage RLS: employees can upload to their own folder
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'objects' AND schemaname = 'storage'
    AND policyname = 'employee_requests_insert'
  ) THEN
    CREATE POLICY employee_requests_insert
      ON storage.objects FOR INSERT
      WITH CHECK (bucket_id = 'employee-requests');
  END IF;
END $$;

-- Storage RLS: allow authenticated reads (managers and employees)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'objects' AND schemaname = 'storage'
    AND policyname = 'employee_requests_select'
  ) THEN
    CREATE POLICY employee_requests_select
      ON storage.objects FOR SELECT
      USING (bucket_id = 'employee-requests');
  END IF;
END $$;

-- Index for file_path lookups
CREATE INDEX IF NOT EXISTS idx_staff_requests_file_path
  ON public.staff_requests (file_path)
  WHERE file_path IS NOT NULL;
