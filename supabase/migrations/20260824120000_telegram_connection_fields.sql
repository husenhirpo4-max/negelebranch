-- Add missing Telegram connection fields to kpi_telegram_settings
-- These fields are needed by the telegram-webhook Edge Function

ALTER TABLE public.kpi_telegram_settings
  ADD COLUMN IF NOT EXISTS telegram_user_id text,
  ADD COLUMN IF NOT EXISTS telegram_first_name text,
  ADD COLUMN IF NOT EXISTS telegram_last_name text,
  ADD COLUMN IF NOT EXISTS telegram_connected_at timestamptz;

-- Index for fast lookup by telegram_chat_id
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_chat_id
  ON public.kpi_telegram_settings(telegram_chat_id);

-- Index for fast lookup by telegram_user_id
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_user_id
  ON public.kpi_telegram_settings(telegram_user_id);
