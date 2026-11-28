-- Ensure app-releases bucket is public and properly configured
UPDATE storage.buckets
SET public = true,
    file_size_limit = 104857600,
    allowed_mime_types = ARRAY['application/vnd.android.package-archive', 'application/octet-stream', 'application/zip']
WHERE id = 'app-releases';

-- Drop and recreate all policies cleanly
DROP POLICY IF EXISTS "public_read_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_upload_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_update_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_delete_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "allow_all_app_releases" ON storage.objects;

-- Allow anyone to read (public downloads)
CREATE POLICY "public_read_app_releases" ON storage.objects
FOR SELECT TO public
USING (bucket_id = 'app-releases');

-- Allow any authenticated user to upload (INSERT)
CREATE POLICY "authenticated_upload_app_releases" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'app-releases');

-- Allow any authenticated user to update (upsert support)
CREATE POLICY "authenticated_update_app_releases" ON storage.objects
FOR UPDATE TO authenticated
USING (bucket_id = 'app-releases')
WITH CHECK (bucket_id = 'app-releases');

-- Allow any authenticated user to delete
CREATE POLICY "authenticated_delete_app_releases" ON storage.objects
FOR DELETE TO authenticated
USING (bucket_id = 'app-releases');
