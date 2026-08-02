-- Employee Credentials table: stores auto-generated login credentials
-- Created by Branch Managers when adding new employees

CREATE TABLE IF NOT EXISTS public.employee_credentials (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  username TEXT NOT NULL UNIQUE,
  plain_password TEXT NOT NULL DEFAULT '1211',
  full_name TEXT NOT NULL DEFAULT '',
  branch TEXT NOT NULL DEFAULT '',
  team TEXT NOT NULL DEFAULT '',
  position TEXT NOT NULL DEFAULT '',
  role TEXT NOT NULL DEFAULT 'staff',
  status TEXT NOT NULL DEFAULT 'active',
  created_by TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Index for fast branch lookups
CREATE INDEX IF NOT EXISTS idx_employee_credentials_branch
  ON public.employee_credentials(branch);

-- Enable RLS
ALTER TABLE public.employee_credentials ENABLE ROW LEVEL SECURITY;

-- Allow all authenticated reads (app uses custom auth, not Supabase Auth)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'employee_credentials' AND policyname = 'allow_all_employee_credentials'
  ) THEN
    CREATE POLICY allow_all_employee_credentials
      ON public.employee_credentials
      FOR ALL
      USING (true)
      WITH CHECK (true);
  END IF;
END $$;

-- Add is_active column to staff_users if not present (for activate/deactivate)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'staff_users' AND column_name = 'position'
  ) THEN
    ALTER TABLE public.staff_users ADD COLUMN position TEXT NOT NULL DEFAULT '';
  END IF;
END $$;
