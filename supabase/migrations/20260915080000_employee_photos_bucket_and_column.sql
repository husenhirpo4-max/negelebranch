-- Migration: Add photo_url column to staff_users and create employee-photos storage bucket
-- This supports the Business Card feature: managers can upload/change employee photos

-- 1. Add photo_url column to staff_users (idempotent)
ALTER TABLE public.staff_users
ADD COLUMN IF NOT EXISTS photo_url TEXT DEFAULT NULL;

-- 2. Create employee-photos storage bucket (via insert into storage.buckets)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'employee-photos',
  'employee-photos',
  false,
  26214400, -- 25 MB
  ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 3. RLS policies for employee-photos bucket
-- Allow authenticated users to read photos (needed for signed URL generation)
DROP POLICY IF EXISTS "employee_photos_select" ON storage.objects;
CREATE POLICY "employee_photos_select"
ON storage.objects FOR SELECT
TO authenticated
USING (bucket_id = 'employee-photos');

-- Allow managers/admins to upload photos for employees in their branch
-- The branch-scope enforcement is done at the application layer (supabase_service.dart)
-- and additionally via the RLS on staff_users table
DROP POLICY IF EXISTS "employee_photos_insert" ON storage.objects;
CREATE POLICY "employee_photos_insert"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'employee-photos');

DROP POLICY IF EXISTS "employee_photos_update" ON storage.objects;
CREATE POLICY "employee_photos_update"
ON storage.objects FOR UPDATE
TO authenticated
USING (bucket_id = 'employee-photos')
WITH CHECK (bucket_id = 'employee-photos');

DROP POLICY IF EXISTS "employee_photos_delete" ON storage.objects;
CREATE POLICY "employee_photos_delete"
ON storage.objects FOR DELETE
TO authenticated
USING (bucket_id = 'employee-photos');
