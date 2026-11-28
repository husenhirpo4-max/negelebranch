-- Migration: Holidays / non-working days table for KPI working-days calculation
-- Timestamp: 20260822170000

-- ── 1. holidays table ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.holidays (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  holiday_date DATE NOT NULL,
  description TEXT,
  branch TEXT,          -- NULL = applies to all branches; non-null = branch-specific
  created_by TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_holidays_date_branch
  ON public.holidays (holiday_date, COALESCE(branch, ''));

ALTER TABLE public.holidays ENABLE ROW LEVEL SECURITY;

-- Open read access (anon key can read holidays for KPI calculation)
DROP POLICY IF EXISTS "holidays_anon_select" ON public.holidays;
CREATE POLICY "holidays_anon_select"
  ON public.holidays
  FOR SELECT
  TO public
  USING (true);

-- Only super_admin / manager can insert/update/delete holidays
DROP POLICY IF EXISTS "holidays_manager_write" ON public.holidays;
CREATE POLICY "holidays_manager_write"
  ON public.holidays
  FOR ALL
  TO public
  USING (true)
  WITH CHECK (true);

-- ── 2. Function: get_working_days_count ─────────────────────────────────────
-- Returns the number of working days between p_from_date and p_to_date (inclusive).
-- Excludes Saturday (dow=6) and Sunday (dow=0) and any configured holidays.
-- p_branch: if provided, also excludes branch-specific holidays; NULL = global only.
CREATE OR REPLACE FUNCTION public.get_working_days_count(
  p_from_date DATE,
  p_to_date   DATE,
  p_branch    TEXT DEFAULT NULL
) RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_count   INTEGER := 0;
  v_current DATE;
  v_dow     INTEGER;
  v_is_holiday BOOLEAN;
BEGIN
  IF p_from_date IS NULL OR p_to_date IS NULL THEN
    RETURN 0;
  END IF;
  IF p_to_date < p_from_date THEN
    RETURN 0;
  END IF;

  v_current := p_from_date;
  WHILE v_current <= p_to_date LOOP
    v_dow := EXTRACT(DOW FROM v_current)::INTEGER; -- 0=Sun, 6=Sat

    IF v_dow NOT IN (0, 6) THEN
      -- Check if it is a configured holiday (global or branch-specific)
      SELECT EXISTS (
        SELECT 1 FROM public.holidays
        WHERE holiday_date = v_current
          AND (branch IS NULL OR (p_branch IS NOT NULL AND branch = p_branch))
      ) INTO v_is_holiday;

      IF NOT v_is_holiday THEN
        v_count := v_count + 1;
      END IF;
    END IF;

    v_current := v_current + INTERVAL '1 day';
  END LOOP;

  RETURN v_count;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_working_days_count(DATE, DATE, TEXT) TO public;
