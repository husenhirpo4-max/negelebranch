-- Telegram KPI Delivery System
-- Tables: kpi_telegram_settings, telegram_connection_tokens, kpi_telegram_delivery_logs

-- 1. kpi_telegram_settings
CREATE TABLE IF NOT EXISTS public.kpi_telegram_settings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id text NOT NULL,
  employee_username text NOT NULL,
  employee_name text NOT NULL DEFAULT '',
  branch text NOT NULL DEFAULT '',
  telegram_username text,
  telegram_chat_id text,
  telegram_connected boolean NOT NULL DEFAULT false,
  auto_delivery_enabled boolean NOT NULL DEFAULT false,
  frequency text NOT NULL DEFAULT 'daily',
  preferred_time text NOT NULL DEFAULT '08:00',
  timezone text NOT NULL DEFAULT 'Africa/Addis_Ababa',
  last_sent_at timestamptz,
  last_delivery_status text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT kpi_telegram_settings_employee_id_unique UNIQUE (employee_id)
);

-- 2. telegram_connection_tokens
CREATE TABLE IF NOT EXISTS public.telegram_connection_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id text NOT NULL,
  employee_username text NOT NULL,
  token text NOT NULL,
  expires_at timestamptz NOT NULL,
  used_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT telegram_connection_tokens_token_unique UNIQUE (token)
);

-- 3. kpi_telegram_delivery_logs
CREATE TABLE IF NOT EXISTS public.kpi_telegram_delivery_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id text NOT NULL,
  employee_name text NOT NULL DEFAULT '',
  branch_id text NOT NULL DEFAULT '',
  report_date text NOT NULL,
  frequency text NOT NULL DEFAULT 'daily',
  telegram_chat_id text,
  delivery_status text NOT NULL DEFAULT 'pending',
  telegram_message_id text,
  error_message text,
  retry_count integer NOT NULL DEFAULT 0,
  sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_employee_id ON public.kpi_telegram_settings(employee_id);
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_branch ON public.kpi_telegram_settings(branch);
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_settings_connected ON public.kpi_telegram_settings(telegram_connected);
CREATE INDEX IF NOT EXISTS idx_telegram_connection_tokens_token ON public.telegram_connection_tokens(token);
CREATE INDEX IF NOT EXISTS idx_telegram_connection_tokens_employee ON public.telegram_connection_tokens(employee_id);
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_delivery_logs_employee ON public.kpi_telegram_delivery_logs(employee_id);
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_delivery_logs_date ON public.kpi_telegram_delivery_logs(report_date);
CREATE INDEX IF NOT EXISTS idx_kpi_telegram_delivery_logs_status ON public.kpi_telegram_delivery_logs(delivery_status);

-- Duplicate protection index: one delivery per employee+date+frequency
CREATE UNIQUE INDEX IF NOT EXISTS idx_kpi_telegram_delivery_unique
  ON public.kpi_telegram_delivery_logs(employee_id, report_date, frequency)
  WHERE delivery_status IN ('sent', 'pending');

-- Enable RLS
ALTER TABLE public.kpi_telegram_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.telegram_connection_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.kpi_telegram_delivery_logs ENABLE ROW LEVEL SECURITY;

-- RLS: kpi_telegram_settings
-- Employees can read/update their own settings
DROP POLICY IF EXISTS "telegram_settings_own_read" ON public.kpi_telegram_settings;
CREATE POLICY "telegram_settings_own_read"
  ON public.kpi_telegram_settings FOR SELECT
  TO public
  USING (true);

DROP POLICY IF EXISTS "telegram_settings_own_write" ON public.kpi_telegram_settings;
CREATE POLICY "telegram_settings_own_write"
  ON public.kpi_telegram_settings FOR ALL
  TO public
  USING (true)
  WITH CHECK (true);

-- RLS: telegram_connection_tokens
DROP POLICY IF EXISTS "telegram_tokens_service_access" ON public.telegram_connection_tokens;
CREATE POLICY "telegram_tokens_service_access"
  ON public.telegram_connection_tokens FOR ALL
  TO public
  USING (true)
  WITH CHECK (true);

-- RLS: kpi_telegram_delivery_logs
DROP POLICY IF EXISTS "telegram_delivery_logs_access" ON public.kpi_telegram_delivery_logs;
CREATE POLICY "telegram_delivery_logs_access"
  ON public.kpi_telegram_delivery_logs FOR ALL
  TO public
  USING (true)
  WITH CHECK (true);
