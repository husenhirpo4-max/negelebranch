-- AGP Deposit Multiplier Configuration
-- Creates a minimal app_settings table to persist the AGP multiplier (1.40)
-- The original Deposit values in the database remain unchanged.
-- The multiplier is applied only at the display/calculation layer.

CREATE TABLE IF NOT EXISTS public.app_settings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  setting_key TEXT NOT NULL UNIQUE,
  setting_value TEXT NOT NULL,
  description TEXT,
  updated_by TEXT,
  updated_at TIMESTAMPTZ DEFAULT now(),
  created_at TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_app_settings_key ON public.app_settings(setting_key);

ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;

-- Allow all authenticated/anon reads (this app uses custom auth, not Supabase Auth)
DROP POLICY IF EXISTS "app_settings_read_all" ON public.app_settings;
CREATE POLICY "app_settings_read_all"
  ON public.app_settings
  FOR SELECT
  TO public
  USING (true);

-- Allow all writes (custom auth handles authorization at app layer)
DROP POLICY IF EXISTS "app_settings_write_all" ON public.app_settings;
CREATE POLICY "app_settings_write_all"
  ON public.app_settings
  FOR ALL
  TO public
  USING (true)
  WITH CHECK (true);

-- Seed the AGP Deposit Multiplier — exactly 1.40, one authoritative record
INSERT INTO public.app_settings (setting_key, setting_value, description, updated_by)
VALUES (
  'AGP_DEPOSIT_MULTIPLIER',
  '1.40',
  'Multiplier applied to the original Deposit target when AGP View is ON. Applied ONLY to Deposit. Original DB values are never modified.',
  'system'
)
ON CONFLICT (setting_key) DO UPDATE
  SET setting_value = EXCLUDED.setting_value,
      description   = EXCLUDED.description,
      updated_at    = now();
