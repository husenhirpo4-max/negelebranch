-- ============================================================
-- Amaro Kele Branch Migration
-- Adds Amaro Kele Branch manager and 12 employees with credentials
-- ============================================================

-- Seed Amaro Kele Branch employees and manager
DO $$
BEGIN
    -- Amaro Kele Branch Manager
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES ('wenpet', 'Wendemagegn Petros Roba', 'Management', 'manager', '4105', 'Amaro Kele Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        full_name = 'Wendemagegn Petros Roba',
        branch = 'Amaro Kele Branch',
        role = 'manager',
        password_hash = '4105',
        is_active = true;

    -- Amaro Kele Branch Staff
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES
        ('melshu', 'Melka Shumi Katur', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true),
        ('deslem', 'Desalegn Lemma Feisa', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true),
        ('marsho', 'Marta Shoke Yanda', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true),
        ('binmar', 'Binalf Maru Dejene', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true),
        ('esaage', 'Esrael Ageze Andeba', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true),
        ('ahmdar', 'Ahmed Daryos Buchullo', 'Team A', 'staff', '6226', 'Amaro Kele Branch', true),
        ('deydej', 'Deyemu Deju Derza', 'Team B', 'staff', '6226', 'Amaro Kele Branch', true),
        ('abdama', 'Abdo Aman Geleto', 'Team B', 'staff', '6226', 'Amaro Kele Branch', true),
        ('temten', 'Temelash Tenbele Tekara', 'Team B', 'staff', '6226', 'Amaro Kele Branch', true),
        ('amtes', 'Amare Tesfaye Areru', 'Team B', 'staff', '6226', 'Amaro Kele Branch', true),
        ('tamesh', 'Tamirat Eshene Gelo', 'Team B', 'staff', '6226', 'Amaro Kele Branch', true),
        ('melday', 'Melkamu Daye Dadi', 'Team B', 'staff', '6226', 'Amaro Kele Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Amaro Kele Branch',
        is_active = true;

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Amaro Kele branch seed failed: %', SQLERRM;
END $$;

-- Seed employee credentials for Amaro Kele Branch
DO $$
BEGIN
    -- Manager credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES ('wenpet', '4105', 'Wendemagegn Petros Roba', 'Amaro Kele Branch', 'Management', 'manager', 'active')
    ON CONFLICT (username) DO UPDATE SET
        plain_password = '4105',
        full_name = 'Wendemagegn Petros Roba',
        branch = 'Amaro Kele Branch',
        role = 'manager',
        status = 'active';

    -- Staff credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES
        ('melshu', '6226', 'Melka Shumi Katur', 'Amaro Kele Branch', 'Team A', 'staff', 'active'),
        ('deslem', '6226', 'Desalegn Lemma Feisa', 'Amaro Kele Branch', 'Team A', 'staff', 'active'),
        ('marsho', '6226', 'Marta Shoke Yanda', 'Amaro Kele Branch', 'Team A', 'staff', 'active'),
        ('binmar', '6226', 'Binalf Maru Dejene', 'Amaro Kele Branch', 'Team A', 'staff', 'active'),
        ('esaage', '6226', 'Esrael Ageze Andeba', 'Amaro Kele Branch', 'Team A', 'staff', 'active'),
        ('ahmdar', '6226', 'Ahmed Daryos Buchullo', 'Amaro Kele Branch', 'Team A', 'staff', 'active'),
        ('deydej', '6226', 'Deyemu Deju Derza', 'Amaro Kele Branch', 'Team B', 'staff', 'active'),
        ('abdama', '6226', 'Abdo Aman Geleto', 'Amaro Kele Branch', 'Team B', 'staff', 'active'),
        ('temten', '6226', 'Temelash Tenbele Tekara', 'Amaro Kele Branch', 'Team B', 'staff', 'active'),
        ('amtes', '6226', 'Amare Tesfaye Areru', 'Amaro Kele Branch', 'Team B', 'staff', 'active'),
        ('tamesh', '6226', 'Tamirat Eshene Gelo', 'Amaro Kele Branch', 'Team B', 'staff', 'active'),
        ('melday', '6226', 'Melkamu Daye Dadi', 'Amaro Kele Branch', 'Team B', 'staff', 'active')
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Amaro Kele Branch',
        status = 'active';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Amaro Kele credentials seed failed: %', SQLERRM;
END $$;
