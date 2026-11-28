-- ============================================================
-- Bulchana Branch Migration
-- Adds Bulchana Branch manager and 14 employees with credentials
-- asnwor has deposit exception (hidden from Daily/Team, visible in Cumulative)
-- ============================================================

-- Seed Bulchana Branch employees and manager
DO $$
BEGIN
    -- Bulchana Branch Manager
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES ('asttad', 'Astert Tadesse Bekele', 'Management', 'manager', '4105', 'Bulchana Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        full_name = 'Astert Tadesse Bekele',
        branch = 'Bulchana Branch',
        role = 'manager',
        password_hash = '4105',
        is_active = true;

    -- Bulchana Branch Staff
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
    VALUES
        ('asnwor', 'Asnaku Worku Bdada',     'Team A', 'staff', '3013', 'Bulchana Branch', true),
        ('medhai', 'Medhanit Haile Gizaw',    'Team A', 'staff', '3013', 'Bulchana Branch', true),
        ('mekred', 'Mekiyu Redi Siraj',       'Team A', 'staff', '3013', 'Bulchana Branch', true),
        ('guyeda', 'Guye Edaso Gudiso',       'Team A', 'staff', '3013', 'Bulchana Branch', true),
        ('dejhun', 'Dejene Hunde',            'Team A', 'staff', '3013', 'Bulchana Branch', true),
        ('besali', 'Beshir Aliyi',            'Team A', 'staff', '3013', 'Bulchana Branch', true),
        ('tamhal', 'Tamene Haliso Lorato',    'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('gizhai', 'Gizachew Hailu Muleta',   'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('temtes', 'Temesgen Tesema Gemede',  'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('abdhaj', 'Abdurehim Haji Tufa',     'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('worgem', 'Worke Gemechu',           'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('abdusm', 'Abduljebar Usman',        'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('enshus', 'Ensa Hussen Kasiro',      'Team B', 'staff', '3013', 'Bulchana Branch', true),
        ('legnig', 'Legese Nigussie',         'Team B', 'staff', '3013', 'Bulchana Branch', true)
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Bulchana Branch',
        is_active = true;

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Bulchana branch seed failed: %', SQLERRM;
END $$;

-- Seed employee credentials for Bulchana Branch
DO $$
BEGIN
    -- Manager credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES ('asttad', '4105', 'Astert Tadesse Bekele', 'Bulchana Branch', 'Management', 'manager', 'active')
    ON CONFLICT (username) DO UPDATE SET
        plain_password = '4105',
        full_name = 'Astert Tadesse Bekele',
        branch = 'Bulchana Branch',
        role = 'manager',
        status = 'active';

    -- Staff credentials
    INSERT INTO public.employee_credentials (username, plain_password, full_name, branch, team, role, status)
    VALUES
        ('asnwor', '3013', 'Asnaku Worku Bdada',    'Bulchana Branch', 'Team A', 'staff', 'active'),
        ('medhai', '3013', 'Medhanit Haile Gizaw',   'Bulchana Branch', 'Team A', 'staff', 'active'),
        ('mekred', '3013', 'Mekiyu Redi Siraj',      'Bulchana Branch', 'Team A', 'staff', 'active'),
        ('guyeda', '3013', 'Guye Edaso Gudiso',      'Bulchana Branch', 'Team A', 'staff', 'active'),
        ('dejhun', '3013', 'Dejene Hunde',           'Bulchana Branch', 'Team A', 'staff', 'active'),
        ('besali', '3013', 'Beshir Aliyi',           'Bulchana Branch', 'Team A', 'staff', 'active'),
        ('tamhal', '3013', 'Tamene Haliso Lorato',   'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('gizhai', '3013', 'Gizachew Hailu Muleta',  'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('temtes', '3013', 'Temesgen Tesema Gemede', 'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('abdhaj', '3013', 'Abdurehim Haji Tufa',    'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('worgem', '3013', 'Worke Gemechu',          'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('abdusm', '3013', 'Abduljebar Usman',       'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('enshus', '3013', 'Ensa Hussen Kasiro',     'Bulchana Branch', 'Team B', 'staff', 'active'),
        ('legnig', '3013', 'Legese Nigussie',        'Bulchana Branch', 'Team B', 'staff', 'active')
    ON CONFLICT (username) DO UPDATE SET
        branch = 'Bulchana Branch',
        status = 'active';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Bulchana credentials seed failed: %', SQLERRM;
END $$;
