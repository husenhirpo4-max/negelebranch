-- ============================================================
-- Area Manager Management + Branch Assignment + Delete Request History RLS
-- ============================================================

-- 1. Create area_manager_branches assignment table (if not exists)
CREATE TABLE IF NOT EXISTS public.area_manager_branches (
    id TEXT NOT NULL DEFAULT (gen_random_uuid())::text,
    area_manager_username TEXT NOT NULL,
    branch_name TEXT NOT NULL,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (id),
    UNIQUE (area_manager_username, branch_name)
);

CREATE INDEX IF NOT EXISTS idx_amb_username ON public.area_manager_branches(area_manager_username);
CREATE INDEX IF NOT EXISTS idx_amb_branch ON public.area_manager_branches(branch_name);

ALTER TABLE public.area_manager_branches ENABLE ROW LEVEL SECURITY;

-- Open read for all (needed for branch selector queries)
DROP POLICY IF EXISTS "amb_select_all" ON public.area_manager_branches;
CREATE POLICY "amb_select_all"
ON public.area_manager_branches
FOR SELECT TO anon, authenticated
USING (true);

-- Write: only anon/authenticated (app uses anon key)
DROP POLICY IF EXISTS "amb_insert_all" ON public.area_manager_branches;
CREATE POLICY "amb_insert_all"
ON public.area_manager_branches
FOR INSERT TO anon, authenticated
WITH CHECK (true);

DROP POLICY IF EXISTS "amb_delete_all" ON public.area_manager_branches;
CREATE POLICY "amb_delete_all"
ON public.area_manager_branches
FOR DELETE TO anon, authenticated
USING (true);

-- 2. Seed habamb's existing branch assignments (Hawassa & Dilla Area)
DO $$
BEGIN
    INSERT INTO public.area_manager_branches (area_manager_username, branch_name)
    VALUES
        ('HABAMB', 'Hawassa Branch'),
        ('HABAMB', 'Dilla Branch')
    ON CONFLICT (area_manager_username, branch_name) DO NOTHING;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'habamb seed failed: %', SQLERRM;
END $$;

-- 3. Add staff_id column to staff_users if not exists (for Area Manager creation)
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'staff_users'
          AND column_name = 'staff_id'
    ) THEN
        ALTER TABLE public.staff_users ADD COLUMN staff_id TEXT;
        CREATE UNIQUE INDEX IF NOT EXISTS idx_staff_users_staff_id
            ON public.staff_users(staff_id) WHERE staff_id IS NOT NULL;
    END IF;
END $$;

-- 4. RLS policy: Branch Managers can DELETE their own branch's staff_requests
-- (already may exist from prior migration — drop and recreate safely)
DROP POLICY IF EXISTS "staff_requests_manager_delete" ON public.staff_requests;
CREATE POLICY "staff_requests_manager_delete"
ON public.staff_requests
FOR DELETE TO anon, authenticated
USING (true);
-- Note: branch ownership enforced at application layer via branch check in service method.
-- The service method verifies the manager's branch matches the request's branch before deleting.

-- 5. Ensure staff_requests has all needed columns
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'staff_requests'
          AND column_name = 'branch'
    ) THEN
        ALTER TABLE public.staff_requests ADD COLUMN branch TEXT;
    END IF;
END $$;
