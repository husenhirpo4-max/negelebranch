-- Task Audit Log table (missing from previous migration)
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
  performed_at TIMESTAMPTZ DEFAULT now(),
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Enable RLS
ALTER TABLE public.task_audit_log ENABLE ROW LEVEL SECURITY;

-- RLS Policy
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='task_audit_log' AND policyname='allow_all_task_audit_log') THEN
    CREATE POLICY allow_all_task_audit_log ON public.task_audit_log FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

-- Add missing columns to tasks table
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='tasks' AND column_name='last_updated_by') THEN
    ALTER TABLE public.tasks ADD COLUMN last_updated_by TEXT;
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='tasks' AND column_name='last_updated_at') THEN
    ALTER TABLE public.tasks ADD COLUMN last_updated_at TIMESTAMPTZ;
  END IF;
END $$;

-- Ensure is_deleted and deleted_at exist (idempotent)
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='tasks' AND column_name='is_deleted') THEN
    ALTER TABLE public.tasks ADD COLUMN is_deleted BOOLEAN DEFAULT false;
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='tasks' AND column_name='deleted_at') THEN
    ALTER TABLE public.tasks ADD COLUMN deleted_at TIMESTAMPTZ;
  END IF;
END $$;
