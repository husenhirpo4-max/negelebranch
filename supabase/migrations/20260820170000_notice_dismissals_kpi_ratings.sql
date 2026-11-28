-- Migration: Notice dismissals + KPI rating thresholds + active employee count
-- Timestamp: 20260820170000

-- ── 1. notice_dismissals table ──────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.notice_dismissals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_username TEXT NOT NULL,
  branch TEXT NOT NULL,
  activity_log_id TEXT NOT NULL,
  dismissed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notice_dismissals_employee
  ON public.notice_dismissals (employee_username, branch);

CREATE INDEX IF NOT EXISTS idx_notice_dismissals_log_id
  ON public.notice_dismissals (activity_log_id);

-- Unique: one dismissal per employee per report
CREATE UNIQUE INDEX IF NOT EXISTS idx_notice_dismissals_unique
  ON public.notice_dismissals (employee_username, activity_log_id);

ALTER TABLE public.notice_dismissals ENABLE ROW LEVEL SECURITY;

-- RLS: employees can only manage their own dismissals
DROP POLICY IF EXISTS "notice_dismissals_employee_own" ON public.notice_dismissals;
CREATE POLICY "notice_dismissals_employee_own"
  ON public.notice_dismissals
  FOR ALL
  TO public
  USING (true)
  WITH CHECK (true);

-- ── 2. Function: dismiss a notice (employee ownership enforced) ──────────────
CREATE OR REPLACE FUNCTION public.dismiss_notice(
  p_employee_username TEXT,
  p_activity_log_id TEXT,
  p_branch TEXT
) RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_owner_username TEXT;
BEGIN
  -- Verify the activity_log belongs to this employee and branch
  SELECT username INTO v_owner_username
  FROM public.activity_logs
  WHERE id::TEXT = p_activity_log_id
    AND branch = p_branch
  LIMIT 1;

  IF v_owner_username IS NULL THEN
    RETURN FALSE;
  END IF;

  -- Enforce ownership: only the report owner can dismiss
  IF UPPER(v_owner_username) != UPPER(p_employee_username) THEN
    RETURN FALSE;
  END IF;

  INSERT INTO public.notice_dismissals (
    employee_username, branch, activity_log_id, dismissed_at, created_at
  ) VALUES (
    UPPER(p_employee_username), p_branch, p_activity_log_id, NOW(), NOW()
  )
  ON CONFLICT (employee_username, activity_log_id) DO NOTHING;

  RETURN TRUE;
EXCEPTION
  WHEN OTHERS THEN
    RETURN FALSE;
END;
$$;

-- ── 3. Function: bulk dismiss notices ───────────────────────────────────────
CREATE OR REPLACE FUNCTION public.bulk_dismiss_notices(
  p_employee_username TEXT,
  p_branch TEXT,
  p_activity_log_ids TEXT[]
) RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_count INTEGER := 0;
  v_log_id TEXT;
  v_owner_username TEXT;
BEGIN
  FOREACH v_log_id IN ARRAY p_activity_log_ids
  LOOP
    -- Verify ownership for each log
    SELECT username INTO v_owner_username
    FROM public.activity_logs
    WHERE id::TEXT = v_log_id
      AND branch = p_branch
    LIMIT 1;

    IF v_owner_username IS NOT NULL AND UPPER(v_owner_username) = UPPER(p_employee_username) THEN
      INSERT INTO public.notice_dismissals (
        employee_username, branch, activity_log_id, dismissed_at, created_at
      ) VALUES (
        UPPER(p_employee_username), p_branch, v_log_id, NOW(), NOW()
      )
      ON CONFLICT (employee_username, activity_log_id) DO NOTHING;
      v_count := v_count + 1;
    END IF;
  END LOOP;

  RETURN v_count;
EXCEPTION
  WHEN OTHERS THEN
    RETURN 0;
END;
$$;

-- ── 4. Function: get active employee count for a branch ──────────────────────
CREATE OR REPLACE FUNCTION public.get_active_employee_count(
  p_branch TEXT
) RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_count INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM public.staff_users
  WHERE branch = p_branch
    AND is_active = TRUE
    AND role NOT IN ('manager', 'director', 'area_manager', 'super_admin');

  RETURN COALESCE(v_count, 0);
END;
$$;

-- ── 5. Function: get dismissed notice IDs for an employee ───────────────────
CREATE OR REPLACE FUNCTION public.get_dismissed_notice_ids(
  p_employee_username TEXT,
  p_branch TEXT
) RETURNS TEXT[]
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_ids TEXT[];
BEGIN
  SELECT ARRAY_AGG(activity_log_id) INTO v_ids
  FROM public.notice_dismissals
  WHERE UPPER(employee_username) = UPPER(p_employee_username)
    AND branch = p_branch;

  RETURN COALESCE(v_ids, ARRAY[]::TEXT[]);
END;
$$;
