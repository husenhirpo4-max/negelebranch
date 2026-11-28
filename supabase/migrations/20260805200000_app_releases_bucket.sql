-- Create public storage bucket for APK releases
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'app-releases',
    'app-releases',
    true,
    104857600,
    ARRAY['application/vnd.android.package-archive', 'application/octet-stream']
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = 104857600,
    allowed_mime_types = ARRAY['application/vnd.android.package-archive', 'application/octet-stream'];

-- RLS: Anyone can read/download APK files (public bucket)
DROP POLICY IF EXISTS "public_read_app_releases" ON storage.objects;
CREATE POLICY "public_read_app_releases" ON storage.objects
FOR SELECT TO public
USING (bucket_id = 'app-releases');

-- RLS: Only authenticated users can upload APK files
DROP POLICY IF EXISTS "authenticated_upload_app_releases" ON storage.objects;
CREATE POLICY "authenticated_upload_app_releases" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'app-releases');

-- RLS: Only authenticated users can update APK files
DROP POLICY IF EXISTS "authenticated_update_app_releases" ON storage.objects;
CREATE POLICY "authenticated_update_app_releases" ON storage.objects
FOR UPDATE TO authenticated
USING (bucket_id = 'app-releases')
WITH CHECK (bucket_id = 'app-releases');

-- RLS: Only authenticated users can delete APK files
DROP POLICY IF EXISTS "authenticated_delete_app_releases" ON storage.objects;
CREATE POLICY "authenticated_delete_app_releases" ON storage.objects
FOR DELETE TO authenticated
USING (bucket_id = 'app-releases');
