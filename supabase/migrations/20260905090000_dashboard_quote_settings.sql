-- Dashboard Quote Configuration
-- Seeds the default selected quote index (0 = first quote) into app_settings.
-- The app_settings table already exists from migration 20260903100000.
-- This migration only adds the DASHBOARD_QUOTE_INDEX record if it does not exist.

INSERT INTO public.app_settings (setting_key, setting_value, description, updated_by)
VALUES (
  'DASHBOARD_QUOTE_INDEX',
  '0',
  'Index (0-14) of the currently selected dashboard quote. Changed by authorized managers via the Quote selector in the Plan Dashboard.',
  'system'
)
ON CONFLICT (setting_key) DO NOTHING;
