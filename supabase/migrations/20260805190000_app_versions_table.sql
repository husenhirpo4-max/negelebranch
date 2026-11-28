-- app_versions table for APK update management
-- Uses version_code (integer) for reliable comparison

CREATE TABLE IF NOT EXISTS public.app_versions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    app_name TEXT NOT NULL DEFAULT 'Daily Activity',
    version_code INTEGER NOT NULL DEFAULT 1,
    version_name TEXT NOT NULL DEFAULT '1.0.0',
    apk_download_url TEXT NOT NULL DEFAULT '',
    release_notes TEXT NOT NULL DEFAULT '',
    force_update BOOLEAN NOT NULL DEFAULT false,
    minimum_supported_version INTEGER NOT NULL DEFAULT 1,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- Index for quick latest version lookup
CREATE INDEX IF NOT EXISTS idx_app_versions_version_code ON public.app_versions(version_code DESC);
CREATE INDEX IF NOT EXISTS idx_app_versions_app_name ON public.app_versions(app_name);

-- Enable RLS
ALTER TABLE public.app_versions ENABLE ROW LEVEL SECURITY;

-- Allow all users to read version info (needed for update check before login completes)
DROP POLICY IF EXISTS "all_read_app_versions" ON public.app_versions;
CREATE POLICY "all_read_app_versions"
ON public.app_versions
FOR SELECT
TO public
USING (true);

-- Allow all authenticated users to insert/update (manager-controlled via admin screen)
DROP POLICY IF EXISTS "admin_manage_app_versions" ON public.app_versions;
CREATE POLICY "admin_manage_app_versions"
ON public.app_versions
FOR ALL
TO public
USING (true)
WITH CHECK (true);

-- Insert initial version row (version 1 = current installed APK)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.app_versions LIMIT 1) THEN
        INSERT INTO public.app_versions (
            app_name,
            version_code,
            version_name,
            apk_download_url,
            release_notes,
            force_update,
            minimum_supported_version
        ) VALUES (
            'Daily Activity',
            1,
            '1.0.0',
            '',
            'Initial release of Daily Activity application.',
            false,
            1
        );
    END IF;
END $$;
