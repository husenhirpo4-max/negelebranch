-- Migration: Add signature_url to branch_letters and app_url to app_versions
-- Timestamp: 20260812800000

-- 1. Add signature_url column to branch_letters (for persistent manager signature)
ALTER TABLE public.branch_letters
ADD COLUMN IF NOT EXISTS signature_url TEXT DEFAULT '';

ALTER TABLE public.branch_letters
ADD COLUMN IF NOT EXISTS signature_storage_path TEXT DEFAULT '';

-- 2. Add app_url column to app_versions (for web app URL updates without APK)
ALTER TABLE public.app_versions
ADD COLUMN IF NOT EXISTS app_url TEXT DEFAULT '';

-- 3. Create signatures storage bucket (for letter signatures)
-- Note: bucket creation is handled via Supabase dashboard or storage API
-- The bucket 'letter-signatures' should be created as public

-- 4. RLS: allow all authenticated users to read branch_letters (for signature retrieval)
-- Existing RLS policies are preserved; we only add the new columns

-- 5. Index for faster signature lookups
CREATE INDEX IF NOT EXISTS idx_branch_letters_signature_url
ON public.branch_letters(signature_url)
WHERE signature_url IS NOT NULL AND signature_url != '';

-- 6. Index for app_url lookups
CREATE INDEX IF NOT EXISTS idx_app_versions_app_url
ON public.app_versions(app_url)
WHERE app_url IS NOT NULL AND app_url != '';
