-- Ensure app-releases bucket exists and is public
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'app-releases',
    'app-releases',
    true,
    209715200,
    ARRAY[
        'application/vnd.android.package-archive',
        'application/octet-stream',
        'application/zip',
        'application/x-zip-compressed'
    ]
)
ON CONFLICT (id) DO UPDATE SET
    public = true,
    file_size_limit = 209715200,
    allowed_mime_types = ARRAY[
        'application/vnd.android.package-archive',
        'application/octet-stream',
        'application/zip',
        'application/x-zip-compressed'
    ];

-- Drop ALL existing policies on storage.objects for app-releases bucket
DROP POLICY IF EXISTS "public_read_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_upload_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_update_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_delete_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "allow_all_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_public_read" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_upload" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_update" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_delete" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_all_access" ON storage.objects;

-- Allow anyone to read/download APK files (public bucket)
CREATE POLICY "app_releases_public_read"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'app-releases');

-- Allow any authenticated user to INSERT (upload) APK files
CREATE POLICY "app_releases_upload"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'app-releases');

-- Allow any authenticated user to UPDATE (upsert) APK files
CREATE POLICY "app_releases_update"
ON storage.objects
FOR UPDATE
TO authenticated
USING (bucket_id = 'app-releases')
WITH CHECK (bucket_id = 'app-releases');

-- Allow any authenticated user to DELETE APK files
CREATE POLICY "app_releases_delete"
ON storage.objects
FOR DELETE
TO authenticated
USING (bucket_id = 'app-releases');
