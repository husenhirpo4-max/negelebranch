-- ============================================================
-- Add Gesese Genene Shemena to Dilla Branch Team A
-- Username: gesgene (first 3 of first name + first 3 of middle name)
-- Password: 1211
-- ============================================================

INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
VALUES ('gesgene', 'Gesese Genene Shemena', 'Dilla Team', 'staff', '1211', 'Dilla Branch', true)
ON CONFLICT (username) DO UPDATE
    SET full_name     = EXCLUDED.full_name,
        team          = EXCLUDED.team,
        role          = EXCLUDED.role,
        password_hash = EXCLUDED.password_hash,
        branch        = EXCLUDED.branch,
        is_active     = EXCLUDED.is_active;
