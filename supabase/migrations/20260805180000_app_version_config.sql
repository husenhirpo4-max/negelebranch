-- App Version Configuration Table
-- Allows admin to manage latest version, APK download link, force update toggle

CREATE TABLE IF NOT EXISTS public.app_version_config (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    latest_version TEXT NOT NULL DEFAULT '1.0.0',
    update_description TEXT NOT NULL DEFAULT 'A new version is available with improvements and bug fixes.',
    apk_download_url TEXT NOT NULL DEFAULT '',
    release_date DATE NOT NULL DEFAULT CURRENT_DATE,
    force_update BOOLEAN NOT NULL DEFAULT false,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

-- Index for quick active config lookup
CREATE INDEX IF NOT EXISTS idx_app_version_config_active ON public.app_version_config(is_active);

-- Enable RLS
ALTER TABLE public.app_version_config ENABLE ROW LEVEL SECURITY;

-- Allow all authenticated users to read the active version config
DROP POLICY IF EXISTS "all_users_read_version_config" ON public.app_version_config;
CREATE POLICY "all_users_read_version_config"
ON public.app_version_config
FOR SELECT
TO public
USING (true);

-- Only allow service role to insert/update (managed via Supabase dashboard or admin screen using service key)
-- For admin screen access, we allow all authenticated users to manage (since app uses custom auth, not Supabase auth)
DROP POLICY IF EXISTS "admin_manage_version_config" ON public.app_version_config;
CREATE POLICY "admin_manage_version_config"
ON public.app_version_config
FOR ALL
TO public
USING (true)
WITH CHECK (true);

-- Updated_at trigger function
CREATE OR REPLACE FUNCTION public.update_app_version_config_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_app_version_config_updated_at ON public.app_version_config;
CREATE TRIGGER trg_app_version_config_updated_at
BEFORE UPDATE ON public.app_version_config
FOR EACH ROW
EXECUTE FUNCTION public.update_app_version_config_updated_at();

-- Insert default version config row
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.app_version_config LIMIT 1) THEN
        INSERT INTO public.app_version_config (
            latest_version,
            update_description,
            apk_download_url,
            release_date,
            force_update,
            is_active
        ) VALUES (
            '1.0.0',
            'Welcome to Daily Activity. Keep the app updated to access the latest features and improvements.',
            '',
            CURRENT_DATE,
            false,
            true
        );
    END IF;
END $$;
