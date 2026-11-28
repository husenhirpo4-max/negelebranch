-- ============================================================
-- Credential Corrections Migration
-- 1. Update Million Kebede Tesfaye username: milked → millionk
--    Password remains 4105 (unchanged)
-- 2. Change Wondo Basha Branch employees default password: 1171 → 1335
--    (Manager milked/millionk password 4105 is NOT changed)
-- ============================================================

-- Step 1: Update Million Kebede Tesfaye username from milked to millionk
-- Only updates username and password — preserves all other account data
DO $$
BEGIN
    -- Update in staff_users table
    UPDATE public.staff_users
    SET username = 'millionk'
    WHERE username = 'milked'
      AND full_name = 'Million Kebede Tesfaye';

    -- Update in employee_credentials table
    UPDATE public.employee_credentials
    SET username = 'millionk'
    WHERE username = 'milked'
      AND full_name = 'Million Kebede Tesfaye';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Million Kebede username update failed: %', SQLERRM;
END $$;

-- Step 2: Change Wondo Basha Branch employees default password from 1171 to 1335
-- Only affects employees (role = 'staff') in Wondo Basha Branch
-- Does NOT change the manager (millionk) password which remains 4105
-- Does NOT affect any other branch
DO $$
BEGIN
    -- Update staff_users for Wondo Basha employees only
    UPDATE public.staff_users
    SET password_hash = '1335'
    WHERE branch = 'Wondo Basha Branch'
      AND role = 'staff'
      AND password_hash = '1171';

    -- Update employee_credentials for Wondo Basha employees only
    UPDATE public.employee_credentials
    SET plain_password = '1335'
    WHERE branch = 'Wondo Basha Branch'
      AND role = 'staff'
      AND plain_password = '1171';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Wondo Basha password update failed: %', SQLERRM;
END $$;
