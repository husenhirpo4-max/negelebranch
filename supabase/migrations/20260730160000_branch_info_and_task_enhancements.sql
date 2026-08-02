-- Branch Info Management Tables
-- Staff Information table (branch-specific reference)
CREATE TABLE IF NOT EXISTS public.branch_staff_info (
  id TEXT PRIMARY KEY,
  branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
  staff_name TEXT NOT NULL,
  staff_id TEXT,
  position TEXT,
  role TEXT DEFAULT 'staff',
  contact_info TEXT,
  is_active BOOLEAN DEFAULT true,
  assignment_info TEXT,
  other_details TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now(),
  created_by TEXT,
  updated_by TEXT
);

-- Ekub Information table
CREATE TABLE IF NOT EXISTS public.branch_ekub_info (
  id TEXT PRIMARY KEY,
  branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
  ekub_name TEXT NOT NULL,
  ekub_details TEXT,
  assigned_staff TEXT[],
  status TEXT DEFAULT 'Active',
  creation_date DATE DEFAULT CURRENT_DATE,
  other_info TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now(),
  created_by TEXT,
  updated_by TEXT
);

-- Activity Information table
CREATE TABLE IF NOT EXISTS public.branch_activity_info (
  id TEXT PRIMARY KEY,
  branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
  activity_name TEXT NOT NULL,
  activity_category TEXT,
  activity_description TEXT,
  activity_rules TEXT,
  other_info TEXT,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now(),
  created_by TEXT,
  updated_by TEXT
);

-- Task Amendment History table
CREATE TABLE IF NOT EXISTS public.task_amendments (
  id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL,
  amendment_date TIMESTAMPTZ DEFAULT now(),
  amended_by TEXT NOT NULL,
  amended_by_name TEXT NOT NULL,
  original_assignment_date TIMESTAMPTZ,
  field_changed TEXT,
  old_value TEXT,
  new_value TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Multi-Ekub assignments: store ekub-staff mappings per task
CREATE TABLE IF NOT EXISTS public.task_ekub_assignments (
  id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL,
  ekub_name TEXT NOT NULL,
  staff_usernames TEXT[] DEFAULT '{}',
  staff_names TEXT[] DEFAULT '{}',
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- Enable RLS
ALTER TABLE public.branch_staff_info ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_ekub_info ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_activity_info ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_amendments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.task_ekub_assignments ENABLE ROW LEVEL SECURITY;

-- RLS Policies (allow all for authenticated service role)
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='branch_staff_info' AND policyname='allow_all_branch_staff_info') THEN
    CREATE POLICY allow_all_branch_staff_info ON public.branch_staff_info FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='branch_ekub_info' AND policyname='allow_all_branch_ekub_info') THEN
    CREATE POLICY allow_all_branch_ekub_info ON public.branch_ekub_info FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='branch_activity_info' AND policyname='allow_all_branch_activity_info') THEN
    CREATE POLICY allow_all_branch_activity_info ON public.branch_activity_info FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='task_amendments' AND policyname='allow_all_task_amendments') THEN
    CREATE POLICY allow_all_task_amendments ON public.task_amendments FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename='task_ekub_assignments' AND policyname='allow_all_task_ekub_assignments') THEN
    CREATE POLICY allow_all_task_ekub_assignments ON public.task_ekub_assignments FOR ALL USING (true) WITH CHECK (true);
  END IF;
END $$;

-- Add delete permission column to tasks if not exists
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='tasks' AND column_name='deleted_at') THEN
    ALTER TABLE public.tasks ADD COLUMN deleted_at TIMESTAMPTZ;
  END IF;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='tasks' AND column_name='is_deleted') THEN
    ALTER TABLE public.tasks ADD COLUMN is_deleted BOOLEAN DEFAULT false;
  END IF;
END $$;
