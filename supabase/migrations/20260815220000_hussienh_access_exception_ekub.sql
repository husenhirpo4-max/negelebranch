-- Migration: hussienh full Arsi Negele access + exception user deposit fields + Ekub block
-- Timestamp: 20260815220000

-- 1. Ensure hussienh has super_admin role AND Arsi Negele Branch
UPDATE staff_users
SET role = 'super_admin',
    branch = 'Arsi Negele Branch',
    is_active = true
WHERE UPPER(username) = 'HUSSIENH';

-- 2. Ensure activity_logs has incremental_ifb_deposit column (may already exist)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'activity_logs' AND column_name = 'incremental_ifb_deposit'
  ) THEN
    ALTER TABLE activity_logs ADD COLUMN incremental_ifb_deposit NUMERIC DEFAULT 0;
  END IF;
END $$;

-- 3. Ensure branch_exception_users table exists (from prior migration, but be safe)
CREATE TABLE IF NOT EXISTS branch_exception_users (
  id SERIAL PRIMARY KEY,
  branch_name TEXT NOT NULL UNIQUE,
  exception_username TEXT NOT NULL,
  set_by TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3b. Ensure exception_fullname column exists (added in this migration)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_name = 'branch_exception_users' AND column_name = 'exception_fullname'
  ) THEN
    ALTER TABLE branch_exception_users ADD COLUMN exception_fullname TEXT;
  END IF;
END $$;

-- 4. Seed/upsert all known exception users (idempotent)
INSERT INTO branch_exception_users (branch_name, exception_username, exception_fullname, set_by)
VALUES
  ('Arsi Negele Branch', 'GIRDEG', 'Girma Deggefa Robi', 'system'),
  ('Dilla Branch', 'REDGIR', 'Rediet Girma Bekele', 'system'),
  ('Amaro Kele Branch', 'BINMAR', 'Binalf Maru Dejene', 'system'),
  ('Bulchana Branch', 'ASNWOR', 'Asnaku Worku Bdada', 'system'),
  ('Wondo Basha Branch', 'ASHADA', 'Ashada', 'system')
ON CONFLICT (branch_name) DO UPDATE
  SET exception_username = EXCLUDED.exception_username,
      exception_fullname = EXCLUDED.exception_fullname,
      updated_at = NOW();

-- 5. RLS: ensure super_admin / anon can read/write all relevant tables
-- (These are already open from prior migrations, but reinforce for hussienh)

-- staff_users: open read for anon (custom auth)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'staff_users' AND policyname = 'allow_anon_read_staff_users'
  ) THEN
    CREATE POLICY allow_anon_read_staff_users ON staff_users FOR SELECT TO anon USING (true);
  END IF;
END $$;

-- activity_logs: open read/write for anon
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'activity_logs' AND policyname = 'allow_anon_all_activity_logs'
  ) THEN
    CREATE POLICY allow_anon_all_activity_logs ON activity_logs FOR ALL TO anon USING (true) WITH CHECK (true);
  END IF;
END $$;

-- activity_approvals: open read/write for anon
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'activity_approvals' AND policyname = 'allow_anon_all_activity_approvals'
  ) THEN
    CREATE POLICY allow_anon_all_activity_approvals ON activity_approvals FOR ALL TO anon USING (true) WITH CHECK (true);
  END IF;
END $$;

-- branch_exception_users: open read/write for anon
ALTER TABLE branch_exception_users ENABLE ROW LEVEL SECURITY;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'branch_exception_users' AND policyname = 'allow_anon_all_branch_exception_users'
  ) THEN
    CREATE POLICY allow_anon_all_branch_exception_users ON branch_exception_users FOR ALL TO anon USING (true) WITH CHECK (true);
  END IF;
END $$;

-- 6. Recreate get_branch_exception_user RPC (idempotent)
CREATE OR REPLACE FUNCTION get_branch_exception_user(p_branch_name TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_username TEXT;
BEGIN
  SELECT exception_username INTO v_username
  FROM branch_exception_users
  WHERE LOWER(branch_name) = LOWER(p_branch_name)
  LIMIT 1;
  RETURN v_username;
END;
$$;

GRANT EXECUTE ON FUNCTION get_branch_exception_user(TEXT) TO anon, authenticated;

-- 7. Recreate set_branch_exception_user RPC (idempotent)
CREATE OR REPLACE FUNCTION set_branch_exception_user(
  p_branch_name TEXT,
  p_exception_username TEXT,
  p_exception_fullname TEXT DEFAULT NULL,
  p_set_by TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO branch_exception_users (branch_name, exception_username, exception_fullname, set_by, updated_at)
  VALUES (p_branch_name, UPPER(p_exception_username), p_exception_fullname, p_set_by, NOW())
  ON CONFLICT (branch_name) DO UPDATE
    SET exception_username = UPPER(EXCLUDED.exception_username),
        exception_fullname = EXCLUDED.exception_fullname,
        set_by = EXCLUDED.set_by,
        updated_at = NOW();
  RETURN jsonb_build_object('success', true);
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION set_branch_exception_user(TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;
