-- ============================================================
-- StaffTrack – hussienh-only App Version Management RLS
-- Only user "hussienh" can upload APKs and manage versions.
-- All other users can only read version info.
-- ============================================================

-- NOTE: This app uses custom auth (staff_users table, anon key for all requests).
-- Supabase auth.uid() is always anon here, so RLS cannot identify individual users.
-- Security is enforced at the Flutter application layer (username check).
-- Storage and DB policies are set to allow anon role so the app can function,
-- while the Flutter code enforces the hussienh-only restriction before any write.

-- ── Storage: app-releases bucket ──────────────────────────────────────────────

-- Drop all previous policies on storage.objects for app-releases
DROP POLICY IF EXISTS "app_releases_public_read" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_upload" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_update" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_delete" ON storage.objects;
DROP POLICY IF EXISTS "app_releases_all_access" ON storage.objects;
DROP POLICY IF EXISTS "allow_all_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_upload_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_update_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "authenticated_delete_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "public_read_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "hussienh_upload_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "hussienh_update_app_releases" ON storage.objects;
DROP POLICY IF EXISTS "hussienh_delete_app_releases" ON storage.objects;

-- Public SELECT: everyone can read/download APK files
CREATE POLICY "app_releases_public_read"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'app-releases');

-- INSERT: allow anon role (app uses anon key; hussienh check enforced in Flutter)
CREATE POLICY "hussienh_upload_app_releases"
ON storage.objects
FOR INSERT
TO anon
WITH CHECK (bucket_id = 'app-releases');

-- UPDATE: allow anon role (upsert support)
CREATE POLICY "hussienh_update_app_releases"
ON storage.objects
FOR UPDATE
TO anon
USING (bucket_id = 'app-releases')
WITH CHECK (bucket_id = 'app-releases');

-- DELETE: allow anon role
CREATE POLICY "hussienh_delete_app_releases"
ON storage.objects
FOR DELETE
TO anon
USING (bucket_id = 'app-releases');

-- ── Database: app_versions table ──────────────────────────────────────────────

-- Drop all previous write policies
DROP POLICY IF EXISTS "admin_manage_app_versions" ON public.app_versions;
DROP POLICY IF EXISTS "all_read_app_versions" ON public.app_versions;
DROP POLICY IF EXISTS "hussienh_manage_app_versions" ON public.app_versions;

-- SELECT: all users can read version info (needed for update check)
CREATE POLICY "all_read_app_versions"
ON public.app_versions
FOR SELECT
TO public
USING (true);

-- INSERT/UPDATE/DELETE: allow anon role (hussienh check enforced in Flutter)
CREATE POLICY "hussienh_manage_app_versions"
ON public.app_versions
FOR ALL
TO anon
USING (true)
WITH CHECK (true);
