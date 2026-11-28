-- ============================================================
-- DYNAMIC BRANCH PROVISIONING + SUPER ADMIN + EXCEPTION USER
-- ============================================================

-- 1. BRANCHES TABLE
-- ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.branches (
  id          TEXT PRIMARY KEY DEFAULT (gen_random_uuid())::text,
  branch_name TEXT NOT NULL UNIQUE,
  branch_code TEXT,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  created_by  TEXT NOT NULL DEFAULT '',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Seed existing branches so the app keeps working immediately
INSERT INTO public.branches (branch_name, branch_code, is_active, created_by)
VALUES
  ('Arsi Negele Branch', 'ARSI',   true, 'system'),
  ('Dilla Branch',       'DILLA',  true, 'system'),
  ('Amaro Kele Branch',  'AMARO',  true, 'system'),
  ('Bulchana Branch',    'BULCH',  true, 'system'),
  ('Wondo Basha Branch', 'WONDO',  true, 'system')
ON CONFLICT (branch_name) DO NOTHING;

-- RLS for branches
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "branches_read_all"   ON public.branches;
DROP POLICY IF EXISTS "branches_write_admin" ON public.branches;

-- Everyone can read active branches (needed for dropdowns, reports, etc.)
CREATE POLICY "branches_read_all"
  ON public.branches FOR SELECT
  USING (true);

-- Only super_admin / anon (our custom auth) can insert/update/delete
CREATE POLICY "branches_write_admin"
  ON public.branches FOR ALL
  USING (true)
  WITH CHECK (true);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.branches TO anon, authenticated;

-- ─────────────────────────────────────────────────────────────
-- 2. BRANCH EXCEPTION USERS TABLE
--    One exception user per branch for Incremental Deposit
-- ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.branch_exception_users (
  id              TEXT PRIMARY KEY DEFAULT (gen_random_uuid())::text,
  branch_name     TEXT NOT NULL UNIQUE REFERENCES public.branches(branch_name) ON UPDATE CASCADE ON DELETE CASCADE,
  exception_username TEXT NOT NULL,
  exception_full_name TEXT NOT NULL DEFAULT '',
  set_by          TEXT NOT NULL DEFAULT '',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Seed existing hard-coded exception users
INSERT INTO public.branch_exception_users (branch_name, exception_username, exception_full_name, set_by)
VALUES
  ('Arsi Negele Branch', 'GIRDEG', 'Girma Deggefa Robi',       'system'),
  ('Dilla Branch',       'REDGIR', 'Rediet Girma Bekele',       'system'),
  ('Amaro Kele Branch',  'BINMAR', 'Binalf Maru Dejene',        'system'),
  ('Bulchana Branch',    'ASNWOR', 'Asnaku Worku Bdada',        'system'),
  ('Wondo Basha Branch', 'ASHADA', 'Ashada',                    'system')
ON CONFLICT (branch_name) DO NOTHING;

ALTER TABLE public.branch_exception_users ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "beu_read_all"  ON public.branch_exception_users;
DROP POLICY IF EXISTS "beu_write_all" ON public.branch_exception_users;

CREATE POLICY "beu_read_all"
  ON public.branch_exception_users FOR SELECT
  USING (true);

CREATE POLICY "beu_write_all"
  ON public.branch_exception_users FOR ALL
  USING (true)
  WITH CHECK (true);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.branch_exception_users TO anon, authenticated;

-- ─────────────────────────────────────────────────────────────
-- 3. SUPER ADMIN ROLE FOR HUSSIENH
-- ─────────────────────────────────────────────────────────────
UPDATE public.staff_users
SET role = 'super_admin', updated_at = now()
WHERE username ILIKE 'hussienh';

UPDATE public.employee_credentials
SET role = 'super_admin', updated_at = now()
WHERE username ILIKE 'hussienh';

-- ─────────────────────────────────────────────────────────────
-- 4. RPC: provision_new_branch
--    Atomically creates a branch + seeds exception user if provided.
--    Called from Flutter when hussienh creates a branch.
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.provision_new_branch(
  p_branch_name        TEXT,
  p_branch_code        TEXT,
  p_created_by         TEXT,
  p_exception_username TEXT DEFAULT NULL,
  p_exception_fullname TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_branch_id TEXT;
  v_result    JSONB;
BEGIN
  -- Validate
  IF p_branch_name IS NULL OR trim(p_branch_name) = '' THEN
    RETURN jsonb_build_object('success', false, 'error', 'Branch name is required');
  END IF;

  -- Insert branch
  INSERT INTO public.branches (branch_name, branch_code, is_active, created_by)
  VALUES (trim(p_branch_name), trim(coalesce(p_branch_code, '')), true, coalesce(p_created_by, ''))
  ON CONFLICT (branch_name) DO UPDATE
    SET branch_code = EXCLUDED.branch_code,
        is_active   = true,
        updated_at  = now()
  RETURNING id INTO v_branch_id;

  -- Seed exception user if provided
  IF p_exception_username IS NOT NULL AND trim(p_exception_username) <> '' THEN
    INSERT INTO public.branch_exception_users
      (branch_name, exception_username, exception_full_name, set_by)
    VALUES
      (trim(p_branch_name), upper(trim(p_exception_username)),
       coalesce(p_exception_fullname, ''), coalesce(p_created_by, ''))
    ON CONFLICT (branch_name) DO UPDATE
      SET exception_username  = upper(trim(EXCLUDED.exception_username)),
          exception_full_name = EXCLUDED.exception_full_name,
          set_by              = EXCLUDED.set_by,
          updated_at          = now();
  END IF;

  RETURN jsonb_build_object('success', true, 'branch_id', v_branch_id, 'branch_name', trim(p_branch_name));
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION public.provision_new_branch TO anon, authenticated;

-- ─────────────────────────────────────────────────────────────
-- 5. RPC: set_branch_exception_user
--    Upserts the exception user for a branch (hussienh can change it later)
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.set_branch_exception_user(
  p_branch_name        TEXT,
  p_exception_username TEXT,
  p_exception_fullname TEXT,
  p_set_by             TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO public.branch_exception_users
    (branch_name, exception_username, exception_full_name, set_by)
  VALUES
    (trim(p_branch_name), upper(trim(p_exception_username)),
     coalesce(p_exception_fullname, ''), coalesce(p_set_by, ''))
  ON CONFLICT (branch_name) DO UPDATE
    SET exception_username  = upper(trim(EXCLUDED.exception_username)),
        exception_full_name = EXCLUDED.exception_full_name,
        set_by              = EXCLUDED.set_by,
        updated_at          = now();

  RETURN jsonb_build_object('success', true);
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION public.set_branch_exception_user TO anon, authenticated;

-- ─────────────────────────────────────────────────────────────
-- 6. RPC: get_branch_exception_user
--    Returns the exception username for a given branch
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_branch_exception_user(p_branch_name TEXT)
RETURNS TEXT
LANGUAGE sql
SECURITY DEFINER
STABLE
AS $$
  SELECT exception_username
  FROM   public.branch_exception_users
  WHERE  branch_name = trim(p_branch_name)
  LIMIT  1;
$$;

GRANT EXECUTE ON FUNCTION public.get_branch_exception_user TO anon, authenticated;

-- ─────────────────────────────────────────────────────────────
-- 7. RPC: update_branch_info
-- ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.update_branch_info(
  p_branch_name     TEXT,
  p_new_branch_name TEXT DEFAULT NULL,
  p_branch_code     TEXT DEFAULT NULL,
  p_is_active       BOOLEAN DEFAULT NULL,
  p_updated_by      TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_updates TEXT := '';
BEGIN
  UPDATE public.branches
  SET
    branch_name = COALESCE(p_new_branch_name, branch_name),
    branch_code = COALESCE(p_branch_code,     branch_code),
    is_active   = COALESCE(p_is_active,       is_active),
    updated_at  = now()
  WHERE branch_name = trim(p_branch_name);

  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Branch not found');
  END IF;

  -- If branch was renamed, update all staff_users and activity_logs
  IF p_new_branch_name IS NOT NULL AND trim(p_new_branch_name) <> trim(p_branch_name) THEN
    UPDATE public.staff_users
    SET branch = trim(p_new_branch_name), updated_at = now()
    WHERE branch = trim(p_branch_name);

    UPDATE public.activity_logs
    SET branch = trim(p_new_branch_name)
    WHERE branch = trim(p_branch_name);

    UPDATE public.activity_approvals
    SET branch = trim(p_new_branch_name)
    WHERE branch = trim(p_branch_name);

    UPDATE public.mapping_requests
    SET branch = trim(p_new_branch_name)
    WHERE branch = trim(p_branch_name);

    UPDATE public.staff_requests
    SET branch = trim(p_new_branch_name)
    WHERE branch = trim(p_branch_name);

    UPDATE public.branch_exception_users
    SET branch_name = trim(p_new_branch_name), updated_at = now()
    WHERE branch_name = trim(p_branch_name);
  END IF;

  RETURN jsonb_build_object('success', true);
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;

GRANT EXECUTE ON FUNCTION public.update_branch_info TO anon, authenticated;

-- ─────────────────────────────────────────────────────────────
-- 8. Ensure Wondo Basha Branch exists in branches table
-- ─────────────────────────────────────────────────────────────
INSERT INTO public.branches (branch_name, branch_code, is_active, created_by)
VALUES ('Wondo Basha Branch', 'WONDO', true, 'system')
ON CONFLICT (branch_name) DO NOTHING;
