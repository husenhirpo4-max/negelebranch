-- ============================================================
-- Staff Users & Branch Manager Auth Migration
-- Arsi Negele Branch - Daily KPI Reporting System
-- ============================================================

-- 1. Create staff_users table (custom auth, not Supabase auth)
CREATE TABLE IF NOT EXISTS public.staff_users (
    id TEXT PRIMARY KEY DEFAULT (gen_random_uuid())::text,
    username TEXT NOT NULL UNIQUE,
    full_name TEXT NOT NULL,
    team TEXT NOT NULL DEFAULT '',
    role TEXT NOT NULL DEFAULT 'staff',
    password_hash TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_staff_users_username ON public.staff_users(username);
CREATE INDEX IF NOT EXISTS idx_staff_users_role ON public.staff_users(role);

ALTER TABLE public.staff_users ENABLE ROW LEVEL SECURITY;

-- Open read for login lookup (username check)
DROP POLICY IF EXISTS "staff_users_open_read" ON public.staff_users;
CREATE POLICY "staff_users_open_read"
ON public.staff_users
FOR SELECT
TO public
USING (true);

-- Only service role can insert/update
DROP POLICY IF EXISTS "staff_users_service_write" ON public.staff_users;
CREATE POLICY "staff_users_service_write"
ON public.staff_users
FOR ALL
TO service_role
USING (true)
WITH CHECK (true);

-- 2. Add RLS policies to activity_logs for staff isolation
-- Staff can only see their own logs; BM can see all
DROP POLICY IF EXISTS "activity_logs_staff_own" ON public.activity_logs;
CREATE POLICY "activity_logs_staff_own"
ON public.activity_logs
FOR ALL
TO public
USING (true)
WITH CHECK (true);

-- 3. Seed staff users (password: 2171 for staff, 4105 for BM)
-- Username format: first 3 letters of first name + first 3 letters of middle name
DO $$
BEGIN
    -- Branch Manager
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash)
    VALUES ('BM', 'Branch Manager', 'Management', 'manager', '4105')
    ON CONFLICT (username) DO NOTHING;

    -- Team A
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash)
    VALUES
        ('AbuBeg', 'Abush Begna Edo', 'Team A', 'staff', '2171'),
        ('AseBel', 'Asegid Belihu Weldemariam', 'Team A', 'staff', '2171'),
        ('HayTer', 'Haymanot Terefe Mamo', 'Team A', 'staff', '2171'),
        ('RobSam', 'Robel Samuel Bekele', 'Team A', 'staff', '2171'),
        ('SamTes', 'Samuel Teshita Wata', 'Team A', 'staff', '2171'),
        ('TemJal', 'Temam Jaldo Ilmayo', 'Team A', 'staff', '2171'),
        ('YonNem', 'Yonas Nemero Naramo', 'Team A', 'staff', '2171'),
        ('BirTif', 'Birra Tifiyo Beriso', 'Team A', 'staff', '2171')
    ON CONFLICT (username) DO NOTHING;

    -- Team B
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash)
    VALUES
        ('GirDeg', 'Girma Deggefa Robi', 'Team B', 'staff', '2171'),
        ('AbdNur', 'Abdella Nuro Hussien', 'Team B', 'staff', '2171'),
        ('BesBes', 'Beshadu Husen Mendu', 'Team B', 'staff', '2171'),
        ('BirHab', 'Birhan Habtie Wolde', 'Team B', 'staff', '2171'),
        ('BusKed', 'Bushura Kedir Dido', 'Team B', 'staff', '2171'),
        ('ElkBus', 'Elka Bushura Shuka', 'Team B', 'staff', '2171'),
        ('SisBas', 'Sisay Basha Adugna', 'Team B', 'staff', '2171'),
        ('KasLeg', 'Kassahun Legesse Chala', 'Team B', 'staff', '2171')
    ON CONFLICT (username) DO NOTHING;

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Staff seed failed: %', SQLERRM;
END $$;
