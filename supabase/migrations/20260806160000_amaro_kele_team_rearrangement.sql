-- ============================================================
-- Amaro Kele Branch Team Rearrangement
-- New arrangement:
--   Team A (TL: Binalf Maru Dejene / BINMAR):
--     Esrael Ageze Andeba (ESAAGE)
--     Abdo Aman Geleto (ABDAMA)
--     Melkamu Daye Dadi (MELDAY)
--     Ayele Alemayehu Mati (AYELEM) — new employee
--     Melka Shumi Katur (MELSHU)
--     Amare Tesfaye Areru (AMTES)
--   Team B (TL: Desalegn Lemma Feisa / DESLEM):
--     Dayamu Deju Derza (DEYDEJ)
--     Ahemed Daryos Buchillo (AHMDAR)
--     Marta Shoke Yanda (MARSHO)
--     Tamirat Eshine Gelo (TAMESH)
--     Temelash Tenbele Tekara (TEMTEN)
-- ============================================================

DO $$
BEGIN
    -- ── Update existing employees to correct teams ──────────────────────────

    -- BINMAR: Team Leader of Team A (keep as Team A)
    UPDATE public.staff_users
    SET team = 'Team A'
    WHERE username = 'binmar' AND branch = 'Amaro Kele Branch';

    -- ESAAGE → Team A
    UPDATE public.staff_users
    SET team = 'Team A'
    WHERE username = 'esaage' AND branch = 'Amaro Kele Branch';

    -- ABDAMA → Team A (was Team B)
    UPDATE public.staff_users
    SET team = 'Team A'
    WHERE username = 'abdama' AND branch = 'Amaro Kele Branch';

    -- MELDAY → Team A (was Team B)
    UPDATE public.staff_users
    SET team = 'Team A'
    WHERE username = 'melday' AND branch = 'Amaro Kele Branch';

    -- MELSHU → Team A (keep as Team A)
    UPDATE public.staff_users
    SET team = 'Team A'
    WHERE username = 'melshu' AND branch = 'Amaro Kele Branch';

    -- AMTES → Team A (was Team B)
    UPDATE public.staff_users
    SET team = 'Team A'
    WHERE username = 'amtes' AND branch = 'Amaro Kele Branch';

    -- DESLEM → Team B (was Team A) — TL of Team B
    UPDATE public.staff_users
    SET team = 'Team B'
    WHERE username = 'deslem' AND branch = 'Amaro Kele Branch';

    -- DEYDEJ → Team B (keep as Team B)
    UPDATE public.staff_users
    SET team = 'Team B'
    WHERE username = 'deydej' AND branch = 'Amaro Kele Branch';

    -- AHMDAR → Team B (was Team A)
    UPDATE public.staff_users
    SET team = 'Team B'
    WHERE username = 'ahmdar' AND branch = 'Amaro Kele Branch';

    -- MARSHO → Team B (was Team A)
    UPDATE public.staff_users
    SET team = 'Team B'
    WHERE username = 'marsho' AND branch = 'Amaro Kele Branch';

    -- TAMESH → Team B (keep as Team B)
    UPDATE public.staff_users
    SET team = 'Team B'
    WHERE username = 'tamesh' AND branch = 'Amaro Kele Branch';

    -- TEMTEN → Team B (keep as Team B)
    UPDATE public.staff_users
    SET team = 'Team B'
    WHERE username = 'temten' AND branch = 'Amaro Kele Branch';

    -- ── Add new employee: Ayele Alemayehu Mati (Team A) ────────────────────
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES ('ayelem', 'Ayele Alemayehu Mati', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        full_name = 'Ayele Alemayehu Mati',
        team = 'Team A',
        branch = 'Amaro Kele Branch',
        is_active = true;

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Amaro Kele team rearrangement failed: %', SQLERRM;
END $$;

-- ── Update employee_credentials to match new team assignments ──────────────
DO $$
BEGIN
    UPDATE public.employee_credentials SET team = 'Team A' WHERE username = 'binmar' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team A' WHERE username = 'esaage' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team A' WHERE username = 'abdama' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team A' WHERE username = 'melday' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team A' WHERE username = 'melshu' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team A' WHERE username = 'amtes'  AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team B' WHERE username = 'deslem' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team B' WHERE username = 'deydej' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team B' WHERE username = 'ahmdar' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team B' WHERE username = 'marsho' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team B' WHERE username = 'tamesh' AND branch = 'Amaro Kele Branch';
    UPDATE public.employee_credentials SET team = 'Team B' WHERE username = 'temten' AND branch = 'Amaro Kele Branch';

    -- Add new employee credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES ('ayelem', '6226', 'Ayele Alemayehu Mati', 'Amaro Kele Branch', 'Team A', 'staff', 'active')
    ON CONFLICT (username) DO UPDATE SET
        plain_password = '6226',
        full_name = 'Ayele Alemayehu Mati',
        branch = 'Amaro Kele Branch',
        team = 'Team A',
        status = 'active';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Amaro Kele credentials update failed: %', SQLERRM;
END $$;
