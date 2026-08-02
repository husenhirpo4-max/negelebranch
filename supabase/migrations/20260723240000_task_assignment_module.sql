-- Task Assignment Module Migration
-- Creates tasks, task_assignments, and task_responses tables

-- ─── TASKS TABLE ────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.tasks (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  task_type TEXT NOT NULL,
  description TEXT,
  priority TEXT NOT NULL DEFAULT 'Normal',
  ekub_name TEXT,
  start_datetime TIMESTAMPTZ NOT NULL,
  due_datetime TIMESTAMPTZ NOT NULL,
  attachment_url TEXT,
  assigned_by TEXT NOT NULL,
  assigned_by_name TEXT NOT NULL DEFAULT 'Branch Manager',
  status TEXT NOT NULL DEFAULT 'Pending',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ─── TASK ASSIGNMENTS TABLE ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.task_assignments (
  id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
  employee_username TEXT NOT NULL,
  employee_name TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'Pending',
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ─── TASK RESPONSES TABLE ────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.task_responses (
  id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL REFERENCES public.tasks(id) ON DELETE CASCADE,
  assignment_id TEXT NOT NULL REFERENCES public.task_assignments(id) ON DELETE CASCADE,
  employee_username TEXT NOT NULL,
  employee_name TEXT NOT NULL,
  completion_status TEXT NOT NULL DEFAULT 'Pending',
  completion_note TEXT,
  evidence_url TEXT,
  completed_at TIMESTAMPTZ,
  submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ─── INDEXES ─────────────────────────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_task_assignments_task_id ON public.task_assignments(task_id);
CREATE INDEX IF NOT EXISTS idx_task_assignments_employee ON public.task_assignments(employee_username);
CREATE INDEX IF NOT EXISTS idx_task_responses_task_id ON public.task_responses(task_id);
CREATE INDEX IF NOT EXISTS idx_task_responses_assignment_id ON public.task_responses(assignment_id);
CREATE INDEX IF NOT EXISTS idx_tasks_status ON public.tasks(status);
CREATE INDEX IF NOT EXISTS idx_tasks_due_datetime ON public.tasks(due_datetime);

-- ─── RLS ─────────────────────────────────────────────────────────────────────
ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_responses ENABLE ROW LEVEL SECURITY;

-- Allow all authenticated operations (app uses custom auth, not Supabase Auth)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'tasks' AND policyname = 'tasks_all'
  ) THEN
    CREATE POLICY tasks_all ON public.tasks FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_assignments' AND policyname = 'task_assignments_all'
  ) THEN
    CREATE POLICY task_assignments_all ON public.task_assignments FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'task_responses' AND policyname = 'task_responses_all'
  ) THEN
    CREATE POLICY task_responses_all ON public.task_responses FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;
