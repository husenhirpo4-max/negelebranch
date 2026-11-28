-- Migration: Monthly Override (hussienh-only) + Account ÷100 marker
-- hussienh can manually override the Monthly value for any Branch Plan indicator.
-- The override takes precedence over the uploaded/calculated monthly value.

-- ─── monthly_overrides table ─────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.monthly_overrides (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  branch_name     text NOT NULL,
  plan_period     text NOT NULL,
  indicator_name  text NOT NULL,
  month           text NOT NULL,
  override_value  numeric NOT NULL DEFAULT 0,
  updated_by      text NOT NULL DEFAULT 'hussienh',
  updated_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE (branch_name, plan_period, indicator_name, month)
);

-- Enable RLS
ALTER TABLE public.monthly_overrides ENABLE ROW LEVEL SECURITY;

-- Only hussienh can write; all authenticated users can read
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'monthly_overrides' AND policyname = 'monthly_overrides_read'
  ) THEN
    CREATE POLICY monthly_overrides_read ON public.monthly_overrides
      FOR SELECT USING (true);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'monthly_overrides' AND policyname = 'monthly_overrides_hussienh_write'
  ) THEN
    CREATE POLICY monthly_overrides_hussienh_write ON public.monthly_overrides
      FOR ALL USING (updated_by = 'hussienh')
      WITH CHECK (updated_by = 'hussienh');
  END IF;
END $$;

-- Grant access
GRANT SELECT ON public.monthly_overrides TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.monthly_overrides TO authenticated;
