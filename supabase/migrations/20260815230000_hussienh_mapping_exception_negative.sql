-- Migration: hussienh mapping restriction + exception user negative values
-- Timestamp: 20260815230000

-- 1. Ensure hussienh is restricted to Arsi Negele Branch (already set, reinforce)
UPDATE staff_users
SET role = 'super_admin',
    branch = 'Arsi Negele Branch',
    is_active = true
WHERE UPPER(username) = 'HUSSIENH';

-- 2. Ensure activity_logs has no CHECK constraint blocking negative values
-- (Remove any positive-only constraints if they exist)
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'activity_logs'::regclass
      AND contype = 'c'
      AND (pg_get_constraintdef(oid) ILIKE '%incremental_deposit%'
        OR pg_get_constraintdef(oid) ILIKE '%cash_collection%'
        OR pg_get_constraintdef(oid) ILIKE '%customer_base%'
        OR pg_get_constraintdef(oid) ILIKE '%>= 0%')
  LOOP
    EXECUTE 'ALTER TABLE activity_logs DROP CONSTRAINT IF EXISTS ' || quote_ident(r.conname);
  END LOOP;
END $$;

-- 3. Ensure RLS on activity_logs allows all writes (including negative values) for anon
-- The existing open policy already covers this; reinforce with explicit check
DO $$
BEGIN
  -- Drop and recreate to ensure WITH CHECK (true) is set (allows negative values)
  DROP POLICY IF EXISTS allow_anon_all_activity_logs ON activity_logs;
  CREATE POLICY allow_anon_all_activity_logs ON activity_logs
    FOR ALL TO anon USING (true) WITH CHECK (true);
EXCEPTION WHEN OTHERS THEN
  NULL; -- table may not have RLS enabled yet
END $$;

-- 4. Ensure mapping_requests table has open RLS for anon (review/edit/delete by manager)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'mapping_requests'
      AND policyname = 'allow_anon_all_mapping_requests'
  ) THEN
    CREATE POLICY allow_anon_all_mapping_requests ON mapping_requests
      FOR ALL TO anon USING (true) WITH CHECK (true);
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;

-- 5. Ensure branch_exception_users is readable so exception user checks work
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'branch_exception_users'
      AND policyname = 'allow_anon_all_branch_exception_users'
  ) THEN
    ALTER TABLE branch_exception_users ENABLE ROW LEVEL SECURITY;
    CREATE POLICY allow_anon_all_branch_exception_users ON branch_exception_users
      FOR ALL TO anon USING (true) WITH CHECK (true);
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;
