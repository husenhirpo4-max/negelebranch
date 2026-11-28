-- ============================================================
-- Area Manager Branch Scope Enforcement
-- RPC: get_authorized_branches_for_user
-- Returns the branches a given user is authorized to access.
-- Area Manager → only their assigned branches from area_manager_branches
-- Director / super_admin → all active branches
-- Manager / staff → their own branch only
-- ============================================================

-- Drop and recreate the RPC
DROP FUNCTION IF EXISTS public.get_authorized_branches_for_user(TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.get_authorized_branches_for_user(
    p_username TEXT,
    p_role     TEXT
)
RETURNS TABLE(branch_name TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    -- Director or super_admin: all active branches
    IF p_role IN ('director', 'super_admin') THEN
        RETURN QUERY
            SELECT b.branch_name::TEXT
            FROM public.branches b
            WHERE b.is_active = true
            ORDER BY b.branch_name;
        RETURN;
    END IF;

    -- Area Manager: only assigned branches
    IF p_role = 'area_manager' THEN
        RETURN QUERY
            SELECT amb.branch_name::TEXT
            FROM public.area_manager_branches amb
            WHERE amb.area_manager_username = UPPER(p_username)
            ORDER BY amb.branch_name;
        RETURN;
    END IF;

    -- Manager / staff: own branch only
    RETURN QUERY
        SELECT su.branch::TEXT
        FROM public.staff_users su
        WHERE UPPER(su.username) = UPPER(p_username)
          AND su.is_active = true
        LIMIT 1;
END;
$$;

-- Grant execute to anon and authenticated (app uses anon key)
GRANT EXECUTE ON FUNCTION public.get_authorized_branches_for_user(TEXT, TEXT) TO anon, authenticated;

-- ============================================================
-- RPC: get_employees_for_authorized_branches
-- Returns active non-manager employees for a list of branches.
-- Used by Area Manager "All Branches" employee selector.
-- ============================================================

DROP FUNCTION IF EXISTS public.get_employees_for_authorized_branches(TEXT, TEXT[]);

CREATE OR REPLACE FUNCTION public.get_employees_for_authorized_branches(
    p_username       TEXT,
    p_branch_names   TEXT[]
)
RETURNS TABLE(
    id              TEXT,
    username        TEXT,
    full_name       TEXT,
    team            TEXT,
    user_role       TEXT,
    branch          TEXT,
    is_active       BOOLEAN,
    position_title  TEXT,
    staff_id        TEXT,
    phone           TEXT,
    email           TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_role TEXT;
BEGIN
    -- Resolve caller role
    SELECT su.role INTO v_role
    FROM public.staff_users su
    WHERE UPPER(su.username) = UPPER(p_username)
      AND su.is_active = true
    LIMIT 1;

    -- Area Manager: verify every requested branch is actually assigned
    IF v_role = 'area_manager' THEN
        -- Return employees only from branches that are BOTH in p_branch_names
        -- AND assigned to this area manager
        RETURN QUERY
            SELECT
                su.id::TEXT,
                su.username::TEXT,
                su.full_name::TEXT,
                su.team::TEXT,
                su.role::TEXT,
                su.branch::TEXT,
                su.is_active,
                COALESCE(su.position, '')::TEXT,
                COALESCE(su.staff_id, '')::TEXT,
                COALESCE(su.phone, '')::TEXT,
                COALESCE(su.email, '')::TEXT
            FROM public.staff_users su
            WHERE su.branch = ANY(p_branch_names)
              AND su.branch IN (
                  SELECT amb.branch_name
                  FROM public.area_manager_branches amb
                  WHERE amb.area_manager_username = UPPER(p_username)
              )
              AND su.is_active = true
              AND su.role NOT IN ('manager', 'director', 'area_manager')
            ORDER BY su.full_name;
        RETURN;
    END IF;

    -- Director / super_admin: all branches in p_branch_names
    IF v_role IN ('director', 'super_admin') THEN
        RETURN QUERY
            SELECT
                su.id::TEXT,
                su.username::TEXT,
                su.full_name::TEXT,
                su.team::TEXT,
                su.role::TEXT,
                su.branch::TEXT,
                su.is_active,
                COALESCE(su.position, '')::TEXT,
                COALESCE(su.staff_id, '')::TEXT,
                COALESCE(su.phone, '')::TEXT,
                COALESCE(su.email, '')::TEXT
            FROM public.staff_users su
            WHERE su.branch = ANY(p_branch_names)
              AND su.is_active = true
              AND su.role NOT IN ('manager', 'director', 'area_manager')
            ORDER BY su.full_name;
        RETURN;
    END IF;

    -- Manager / staff: single branch (first element of p_branch_names)
    RETURN QUERY
        SELECT
            su.id::TEXT,
            su.username::TEXT,
            su.full_name::TEXT,
            su.team::TEXT,
            su.role::TEXT,
            su.branch::TEXT,
            su.is_active,
            COALESCE(su.position, '')::TEXT,
            COALESCE(su.staff_id, '')::TEXT,
            COALESCE(su.phone, '')::TEXT,
            COALESCE(su.email, '')::TEXT
        FROM public.staff_users su
        WHERE su.branch = p_branch_names[1]
          AND su.is_active = true
          AND su.role NOT IN ('manager', 'director', 'area_manager')
        ORDER BY su.full_name;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_employees_for_authorized_branches(TEXT, TEXT[]) TO anon, authenticated;

-- ============================================================
-- Ensure area_manager_branches RLS allows area managers to read
-- their own assignments (needed for branch selector queries)
-- ============================================================

-- Already exists from prior migration; ensure it covers area_manager role
DROP POLICY IF EXISTS "amb_select_all" ON public.area_manager_branches;
CREATE POLICY "amb_select_all"
ON public.area_manager_branches
FOR SELECT TO anon, authenticated
USING (true);
