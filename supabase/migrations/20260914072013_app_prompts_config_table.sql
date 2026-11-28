-- Migration: app_prompts configuration table
-- Stores developer prompts and app configuration metadata

-- 1. Create the app_prompts table
CREATE TABLE IF NOT EXISTS public.app_prompts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    feature_name TEXT NOT NULL UNIQUE,
    prompt_content TEXT NOT NULL,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Enable Row Level Security
ALTER TABLE public.app_prompts ENABLE ROW LEVEL SECURITY;

-- 3. Policy: Allow read access to authenticated users
DROP POLICY IF EXISTS "Allow authenticated read on app_prompts" ON public.app_prompts;
CREATE POLICY "Allow authenticated read on app_prompts"
    ON public.app_prompts
    FOR SELECT
    TO authenticated
    USING (true);

-- 4. Updated_at trigger function
CREATE OR REPLACE FUNCTION public.update_app_prompts_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_app_prompts_updated_at ON public.app_prompts;
CREATE TRIGGER set_app_prompts_updated_at
    BEFORE UPDATE ON public.app_prompts
    FOR EACH ROW
    EXECUTE FUNCTION public.update_app_prompts_updated_at();

-- 5. Upsert the unified master prompt configuration
INSERT INTO public.app_prompts (feature_name, prompt_content, metadata)
VALUES (
    'dashboard_header_and_export_v1',
    'Dynamic Column Header: Bind 4th column header to display ${selectedMonth} Plan based on existing month dropdown. Preserve calculations. Export PNG: High-DPI canvas capture (scale: 4) with antialiased text. Use navigator.share({ files: [file] }) on mobile for direct photo saving.',
    '{"app_module": "Plan Display Dashboard", "version": "1.0", "target_components": ["DynamicTableHeader", "ExportPNGHandler"]}'::jsonb
)
ON CONFLICT (feature_name) DO UPDATE
    SET prompt_content = EXCLUDED.prompt_content,
        metadata = EXCLUDED.metadata,
        updated_at = NOW();
