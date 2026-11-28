-- Migration: Admin layout preferences + manager menu order
-- Timestamp: 20260822200000

-- ─── 1. Report layout preferences (hussienh only) ────────────────────────────
CREATE TABLE IF NOT EXISTS public.report_layout_preferences (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  report_type   text NOT NULL,          -- 'kpi_report' | 'team_report' | 'employee_activity' | 'performer_ranking'
  layout_data   jsonb NOT NULL DEFAULT '{}',  -- column widths, font sizes, alignment, row heights
  created_by    text NOT NULL,
  updated_at    timestamptz NOT NULL DEFAULT now()
);

-- Unique per report type (one layout per report)
CREATE UNIQUE INDEX IF NOT EXISTS report_layout_preferences_report_type_idx
  ON public.report_layout_preferences (report_type);

-- RLS
ALTER TABLE public.report_layout_preferences ENABLE ROW LEVEL SECURITY;

-- Only hussienh (super_admin) can write; everyone can read
DROP POLICY IF EXISTS "report_layout_read" ON public.report_layout_preferences;
CREATE POLICY "report_layout_read"
  ON public.report_layout_preferences FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "report_layout_write_hussienh" ON public.report_layout_preferences;
CREATE POLICY "report_layout_write_hussienh"
  ON public.report_layout_preferences FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = (current_setting('app.current_user_id', true))
        AND (su.role = 'super_admin' OR upper(su.username) = 'HUSSIENH')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff_users su
      WHERE su.id::text = (current_setting('app.current_user_id', true))
        AND (su.role = 'super_admin' OR upper(su.username) = 'HUSSIENH')
    )
  );

-- ─── 2. Manager menu order ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.manager_menu_order (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     text NOT NULL UNIQUE,
  menu_order  jsonb NOT NULL DEFAULT '[]',   -- ordered list of tab branchIndex values
  updated_at  timestamptz NOT NULL DEFAULT now()
);

-- RLS
ALTER TABLE public.manager_menu_order ENABLE ROW LEVEL SECURITY;

-- Each manager can only read/write their own order
DROP POLICY IF EXISTS "menu_order_own" ON public.manager_menu_order;
CREATE POLICY "menu_order_own"
  ON public.manager_menu_order FOR ALL
  USING (user_id = (current_setting('app.current_user_id', true)))
  WITH CHECK (user_id = (current_setting('app.current_user_id', true)));

-- ─── 3. Activity sync log (audit trail for activity amendments) ───────────────
CREATE TABLE IF NOT EXISTS public.activity_amendment_log (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  activity_type_id text NOT NULL,
  old_name        text,
  new_name        text,
  old_report_type text,
  new_report_type text,
  amended_by      text NOT NULL,
  amended_at      timestamptz NOT NULL DEFAULT now(),
  affected_rows   int DEFAULT 0
);

ALTER TABLE public.activity_amendment_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "activity_amendment_log_read" ON public.activity_amendment_log;
CREATE POLICY "activity_amendment_log_read"
  ON public.activity_amendment_log FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "activity_amendment_log_insert" ON public.activity_amendment_log;
CREATE POLICY "activity_amendment_log_insert"
  ON public.activity_amendment_log FOR INSERT
  WITH CHECK (true);
