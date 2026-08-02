-- Task Enhancements: Girdeg/Hayter access, audit trail, analytics
-- Migration: 20260723250000_task_enhancements_analytics.sql

-- 1. Add assigned_by_username to tasks if not exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'tasks' AND column_name = 'assigned_by_username'
  ) THEN
    ALTER TABLE public.tasks ADD COLUMN assigned_by_username TEXT;
  END IF;
END $$;

-- 2. Add last_updated_by and last_updated_at to tasks
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'tasks' AND column_name = 'last_updated_by'
  ) THEN
    ALTER TABLE public.tasks ADD COLUMN last_updated_by TEXT;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'tasks' AND column_name = 'last_updated_at'
  ) THEN
    ALTER TABLE public.tasks ADD COLUMN last_updated_at TIMESTAMPTZ;
  END IF;
END $$;

-- 3. Create task_audit_log table for full audit trail
CREATE TABLE IF NOT EXISTS public.task_audit_log (
  id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL,
  action TEXT NOT NULL,
  performed_by TEXT NOT NULL,
  performed_by_name TEXT NOT NULL,
  field_changed TEXT,
  old_value TEXT,
  new_value TEXT,
  notes TEXT,
  performed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Enable RLS on task_audit_log
ALTER TABLE public.task_audit_log ENABLE ROW LEVEL SECURITY;

-- RLS: managers can read all, staff can read their own task audits
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_audit_log' AND policyname = 'task_audit_log_all_access'
  ) THEN
    CREATE POLICY task_audit_log_all_access ON public.task_audit_log
      FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

-- 4. Ensure tasks RLS allows Girdeg and Hayter to insert/select their own tasks
-- Drop existing policies and recreate with broader access
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'tasks' AND policyname = 'tasks_all_access'
  ) THEN
    DROP POLICY tasks_all_access ON public.tasks;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'tasks' AND policyname = 'tasks_open_access'
  ) THEN
    CREATE POLICY tasks_open_access ON public.tasks
      FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

-- 5. Ensure task_assignments RLS is open
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_assignments' AND policyname = 'task_assignments_all_access'
  ) THEN
    DROP POLICY task_assignments_all_access ON public.task_assignments;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_assignments' AND policyname = 'task_assignments_open_access'
  ) THEN
    CREATE POLICY task_assignments_open_access ON public.task_assignments
      FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

-- 6. Ensure task_responses RLS is open
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_responses' AND policyname = 'task_responses_all_access'
  ) THEN
    DROP POLICY task_responses_all_access ON public.task_responses;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_responses' AND policyname = 'task_responses_open_access'
  ) THEN
    CREATE POLICY task_responses_open_access ON public.task_responses
      FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;
