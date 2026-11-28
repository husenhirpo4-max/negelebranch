-- Fix telegram_connection_tokens: add employee_username column if missing
-- Fix kpi_telegram_settings: ensure all required columns exist
-- This migration is idempotent (safe to run multiple times)

-- Add employee_username to telegram_connection_tokens if not present
ALTER TABLE public.telegram_connection_tokens
  ADD COLUMN IF NOT EXISTS employee_username text NOT NULL DEFAULT '';

-- Add telegram_first_name and telegram_last_name to kpi_telegram_settings if not present
ALTER TABLE public.kpi_telegram_settings
  ADD COLUMN IF NOT EXISTS telegram_user_id text,
  ADD COLUMN IF NOT EXISTS telegram_first_name text,
  ADD COLUMN IF NOT EXISTS telegram_last_name text,
  ADD COLUMN IF NOT EXISTS telegram_connected_at timestamptz;

-- Ensure indexes exist for fast lookups
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_chat_id
  ON public.kpi_telegram_settings(telegram_chat_id);

CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_user_id
  ON public.kpi_telegram_settings(telegram_user_id);

CREATE INDEX IF NOT EXISTS idx_telegram_connection_tokens_employee_username
  ON public.telegram_connection_tokens(employee_username);

-- Ensure the token unique constraint exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'telegram_connection_tokens_token_unique'
  ) THEN
    ALTER TABLE public.telegram_connection_tokens
      ADD CONSTRAINT telegram_connection_tokens_token_unique UNIQUE (token);
  END IF;
END $$;
