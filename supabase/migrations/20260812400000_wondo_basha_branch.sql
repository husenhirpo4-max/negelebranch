-- ============================================================
-- Wondo Basha Branch Migration
-- Adds Wondo Basha Branch manager and 16 employees with credentials
-- ashada (Ashiro Adane Marasa) has deposit exception identical to
-- girdeg, redgir, binmar, asnwor — fifth configured exception user
-- ============================================================

-- Seed Wondo Basha Branch employees and manager
DO $$
BEGIN
    -- Wondo Basha Branch Manager
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES ('milked', 'Million Kebede Tesfaye', 'Management', 'manager', '4105', 'Wondo Basha Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        full_name = 'Million Kebede Tesfaye',
        branch = 'Wondo Basha Branch',
        role = 'manager',
        password_hash = '4105',
        is_active = true;

    -- Wondo Basha Branch Team A Staff
    -- NOTE: ashada is the APPROVED username for Ashiro Adane Marasa (exception: ashiada must NOT be used)
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES
        ('ashada', 'Ashiro Adane Marasa',       'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('testes', 'Tesfaye Teshome Fisa',       'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('mitpaw', 'Mitiku Pawulos Bina',         'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('yisbar', 'Yisak Barara Yenare',         'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('zengir', 'Zenebe Girma Mengesha',       'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('mardes', 'Marshet Desalegn Dalore',     'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('habkdd', 'Habib Kddiro Abdulkadir',     'Team A', 'staff', '1171', 'Wondo Basha Branch', true),
        ('sebnad', 'Seble Nadew Nana',            'Team A', 'staff', '1171', 'Wondo Basha Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Wondo Basha Branch',
        is_active = true;

    -- Wondo Basha Branch Team B Staff
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES
        ('kitmer', 'Kitessa Mersa Manamo',        'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('bergir', 'Bereket Girma Tadese',         'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('amabek', 'Amanuel Bekele Beriso',        'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('marzel', 'Markos Zeleke Gacheno',        'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('teslen', 'Teshita Lenjiso Tesiso',       'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('fikdan', 'Fikadu Dancha Kamiso',         'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('leyhus', 'Leyla Husen Gerbi',            'Team B', 'staff', '1171', 'Wondo Basha Branch', true),
        ('zerdeb', 'Zeraferaw Debele Hordofa',     'Team B', 'staff', '1171', 'Wondo Basha Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Wondo Basha Branch',
        is_active = true;

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Wondo Basha branch seed failed: %', SQLERRM;
END $$;

-- Seed employee credentials for Wondo Basha Branch
DO $$
BEGIN
    -- Manager credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES ('milked', '4105', 'Million Kebede Tesfaye', 'Wondo Basha Branch', 'Management', 'manager', 'active')
    ON CONFLICT (username) DO UPDATE SET
        plain_password = '4105',
        full_name = 'Million Kebede Tesfaye',
        branch = 'Wondo Basha Branch',
        role = 'manager',
        status = 'active';

    -- Team A credentials
    -- ashada is the ONLY approved username for Ashiro Adane Marasa
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES
        ('ashada', '1171', 'Ashiro Adane Marasa',       'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('testes', '1171', 'Tesfaye Teshome Fisa',       'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('mitpaw', '1171', 'Mitiku Pawulos Bina',         'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('yisbar', '1171', 'Yisak Barara Yenare',         'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('zengir', '1171', 'Zenebe Girma Mengesha',       'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('mardes', '1171', 'Marshet Desalegn Dalore',     'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('habkdd', '1171', 'Habib Kddiro Abdulkadir',     'Wondo Basha Branch', 'Team A', 'staff', 'active'),
        ('sebnad', '1171', 'Seble Nadew Nana',            'Wondo Basha Branch', 'Team A', 'staff', 'active')
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Wondo Basha Branch',
        status = 'active';

    -- Team B credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES
        ('kitmer', '1171', 'Kitessa Mersa Manamo',        'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('bergir', '1171', 'Bereket Girma Tadese',         'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('amabek', '1171', 'Amanuel Bekele Beriso',        'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('marzel', '1171', 'Markos Zeleke Gacheno',        'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('teslen', '1171', 'Teshita Lenjiso Tesiso',       'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('fikdan', '1171', 'Fikadu Dancha Kamiso',         'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('leyhus', '1171', 'Leyla Husen Gerbi',            'Wondo Basha Branch', 'Team B', 'staff', 'active'),
        ('zerdeb', '1171', 'Zeraferaw Debele Hordofa',     'Wondo Basha Branch', 'Team B', 'staff', 'active')
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Wondo Basha Branch',
        status = 'active';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Wondo Basha credentials seed failed: %', SQLERRM;
END $$;

-- Safety guard: ensure ashiada does NOT exist (it must never be created for Ashiro)
DO $$
BEGIN
    -- If ashiada was accidentally created, remove it (it is not a valid account)
    DELETE FROM public.employee_credentials WHERE username = 'ashiada';
    DELETE FROM public.staff_users WHERE username = 'ashiada';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'ashiada cleanup check: %', SQLERRM;
END $$;
