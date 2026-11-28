-- Migration: Fix employee-photos Storage RLS policies
-- Root cause: The previous migration created policies with TO authenticated,
-- but this application uses custom auth (staff_users table) with the anon key.
-- auth.uid() is NULL for anon requests, so TO authenticated policies never match.
-- Fix: Remove the TO authenticated restriction to match the working pattern
-- used by branch-info-docs, employee-requests, and other existing buckets.

-- Drop the incorrectly scoped policies from the previous migration
DROP POLICY IF EXISTS "employee_photos_select" ON storage.objects;
DROP POLICY IF EXISTS "employee_photos_insert" ON storage.objects;
DROP POLICY IF EXISTS "employee_photos_update" ON storage.objects;
DROP POLICY IF EXISTS "employee_photos_delete" ON storage.objects;

-- Recreate without role restriction (matches branch-info-docs pattern)
-- Branch-scope authorization is enforced at the application layer in supabase_service.dart
-- (uploadEmployeePhoto verifies manager branch matches employee branch before upload)

CREATE POLICY "employee_photos_select"
ON storage.objects FOR SELECT
USING (bucket_id = 'employee-photos');

CREATE POLICY "employee_photos_insert"
ON storage.objects FOR INSERT
WITH CHECK (bucket_id = 'employee-photos');

CREATE POLICY "employee_photos_update"
ON storage.objects FOR UPDATE
USING (bucket_id = 'employee-photos')
WITH CHECK (bucket_id = 'employee-photos');

CREATE POLICY "employee_photos_delete"
ON storage.objects FOR DELETE
USING (bucket_id = 'employee-photos');
