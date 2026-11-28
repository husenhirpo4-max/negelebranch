-- ============================================================
-- Fix Login: Drop Recursive staff_users RLS Policy
-- 
-- Root cause: The "director_read_all_staff_users" policy added in
-- 20260822110000_special_director_user_rls.sql queries public.staff_users
-- from WITHIN a policy on public.staff_users — this causes infinite
-- recursion and blocks ALL queries on staff_users, including login.
--
-- The existing "staff_users_anon_select" policy (USING true) already
-- grants full read access to anon role, so the director policy is
-- both redundant and harmful.
--
-- Also drops the recursive super_admin INSERT/UPDATE policies from the
-- same migration for the same reason.
-- ============================================================

-- Drop the recursive SELECT policy on staff_users
DROP POLICY IF EXISTS "director_read_all_staff_users" ON public.staff_users;

-- Drop the recursive INSERT policy on staff_users
DROP POLICY IF EXISTS "super_admin_can_insert_director_users" ON public.staff_users;

-- Drop the recursive UPDATE policy on staff_users
DROP POLICY IF EXISTS "super_admin_can_update_director_users" ON public.staff_users;

-- Ensure the open anon SELECT policy still exists (restore if missing)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_users'
      AND policyname = 'staff_users_anon_select'
  ) THEN
    CREATE POLICY "staff_users_anon_select"
      ON public.staff_users
      FOR SELECT
      TO anon
      USING (true);
  END IF;
END $$;

-- Ensure the open anon INSERT policy still exists (restore if missing)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_users'
      AND policyname = 'staff_users_anon_insert'
  ) THEN
    CREATE POLICY "staff_users_anon_insert"
      ON public.staff_users
      FOR INSERT
      TO anon
      WITH CHECK (true);
  END IF;
END $$;

-- Ensure the open anon UPDATE policy still exists (restore if missing)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'staff_users'
      AND policyname = 'staff_users_anon_update'
  ) THEN
    CREATE POLICY "staff_users_anon_update"
      ON public.staff_users
      FOR UPDATE
      TO anon
      USING (true)
      WITH CHECK (true);
  END IF;
END $$;

-- Restore hussienh password to 4105 in case it was changed
-- (safe: only updates if password_hash is not already 4105)
UPDATE public.staff_users
SET password_hash = '4105',
    is_active = true,
    role = 'super_admin',
    updated_at = NOW()
WHERE UPPER(username) = 'HUSSIENH'
  AND password_hash != '4105';

-- Ensure hussienh is active regardless
UPDATE public.staff_users
SET is_active = true,
    updated_at = NOW()
WHERE UPPER(username) = 'HUSSIENH'
  AND is_active = false;
