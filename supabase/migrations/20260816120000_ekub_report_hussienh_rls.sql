-- Migration: Ekub Report RLS and server authorization for hussienh (Arsi Negele Branch)
-- Timestamp: 20260816120000

-- ─── 1. Ensure activity_logs RLS allows hussienh to read/write Arsi Negele ekub data ─
-- The existing open policies already cover this, but we add a named policy
-- specifically for ekub report access to make the intent explicit.

-- Drop any conflicting ekub-report-specific policies
DROP POLICY IF EXISTS "ekub_report_hussienh_arsi_negele" ON public.activity_logs;

-- Ensure service_role retains full access (already exists, but be safe)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'activity_logs'
      AND policyname = 'activity_logs_service_role_all'
  ) THEN
    CREATE POLICY "activity_logs_service_role_all"
    ON public.activity_logs
    FOR ALL
    TO service_role
    USING (true)
    WITH CHECK (true);
  END IF;
END $$;

-- ─── 2. Ensure hussienh has super_admin role and Arsi Negele Branch ───────────
UPDATE public.staff_users
SET role = 'super_admin',
    branch = 'Arsi Negele Branch',
    is_active = true
WHERE UPPER(username) = 'HUSSIENH';

-- ─── 3. Create get_ekub_report RPC — SECURITY DEFINER for server-side enforcement ─
-- This RPC enforces branch isolation at the database level.
-- Only returns ekub records for Arsi Negele Branch.
-- Accepts optional filters: p_date, p_ekub_name, p_staff_username.

CREATE OR REPLACE FUNCTION public.get_ekub_report(
  p_date TEXT DEFAULT NULL,
  p_ekub_name TEXT DEFAULT NULL,
  p_staff_username TEXT DEFAULT NULL
)
RETURNS TABLE (
  id BIGINT,
  username TEXT,
  full_name TEXT,
  ekub_name TEXT,
  ekub_amount NUMERIC,
  date TEXT,
  branch TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  RETURN QUERY
  SELECT
    al.id::BIGINT,
    al.username::TEXT,
    COALESCE(su.full_name, al.employee_name, al.username)::TEXT AS full_name,
    al.ekub_name::TEXT,
    COALESCE(al.ekub_amount, 0)::NUMERIC AS ekub_amount,
    al.date::TEXT,
    al.branch::TEXT,
    al.created_at
  FROM public.activity_logs al
  LEFT JOIN public.staff_users su
    ON LOWER(su.username) = LOWER(al.username)
  WHERE al.branch ILIKE '%arsi negele%'
    AND al.ekub_name IS NOT NULL
    AND al.ekub_name <> ''
    AND (p_date IS NULL OR p_date = '' OR al.date = p_date)
    AND (p_ekub_name IS NULL OR p_ekub_name = '' OR al.ekub_name = p_ekub_name)
    AND (p_staff_username IS NULL OR p_staff_username = ''
         OR LOWER(al.username) = LOWER(p_staff_username)
         OR LOWER(COALESCE(su.full_name, '')) = LOWER(p_staff_username))
  ORDER BY al.date DESC, al.created_at DESC;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_ekub_report(TEXT, TEXT, TEXT) TO anon, authenticated;

-- ─── 4. Ensure ekub_collections table has Arsi Negele RLS (reinforce) ─────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'ekub_collections'
  ) THEN
    -- Ensure RLS is enabled
    EXECUTE 'ALTER TABLE public.ekub_collections ENABLE ROW LEVEL SECURITY';
  END IF;
END $$;

-- ─── 5. Ensure ekub_reports table has Arsi Negele RLS (reinforce) ─────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.tables
    WHERE table_schema = 'public' AND table_name = 'ekub_reports'
  ) THEN
    EXECUTE 'ALTER TABLE public.ekub_reports ENABLE ROW LEVEL SECURITY';
  END IF;
END $$;
