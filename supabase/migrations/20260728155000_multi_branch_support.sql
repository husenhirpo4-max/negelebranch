-- ============================================================
-- Multi-Branch Support Migration
-- Adds branch field to staff_users and seeds Dilla Branch employees
-- ============================================================

-- 1. Add branch column to staff_users (idempotent)
ALTER TABLE public.staff_users
ADD COLUMN IF NOT EXISTS branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch';

-- 2. Update existing Arsi Negele employees to have correct branch
DO $$
BEGIN
    UPDATE public.staff_users
    SET branch = 'Arsi Negele Branch'
    WHERE branch = '' OR branch IS NULL OR branch = 'Arsi Negele Branch';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Branch update failed: %', SQLERRM;
END $$;

-- 3. Seed Dilla Branch employees and manager
DO $$
BEGIN
    -- Dilla Branch Manager
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch)
    VALUES ('HabAle', 'Habtamu Alemayehu Ayele', 'Management', 'manager', '4105', 'Dilla Branch')
    ON CONFLICT (username) DO UPDATE SET branch = 'Dilla Branch', role = 'manager';

    -- Dilla Branch Staff
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch)
    VALUES
        ('RedGir', 'Rediet Girma Bekele', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('HenKif', 'Henock Kifle Tesemma', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('TsiAdi', 'Tsion Adisu Birhanu', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('EmeTab', 'Emebet Tabor Fita', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('WolHab', 'Woldeab Habte Woldesenbet', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('TenZew', 'Tenagne Zewude Shenekute', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('MesAga', 'Meselech Aga Geleta', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('TisJar', 'Tise Jara Wako', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('SinKif', 'Sintayehu Kifle Nigbo', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('TsiTes', 'Tsion Teshome Naba', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('HanJem', 'Hanan Jemal Shore', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('ChaGar', 'Chala Garomsa Korbu', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('FitGez', 'Fitsum Gezahegn Kenate', 'Dilla Team', 'staff', '2171', 'Dilla Branch'),
        ('FerFek', 'Fereja Fekadu Woldgiorgis', 'Dilla Team', 'staff', '2171', 'Dilla Branch')
    ON CONFLICT (username) DO UPDATE SET branch = 'Dilla Branch';

    -- Ensure Arsi Negele Branch Manager has correct branch
    INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch)
    VALUES ('HusHir', 'Hussien Hirpo Boke', 'Management', 'manager', '4105', 'Arsi Negele Branch')
    ON CONFLICT (username) DO UPDATE SET branch = 'Arsi Negele Branch', role = 'manager';

    -- Update existing BM record if it was the generic 'BM' username
    UPDATE public.staff_users
    SET branch = 'Arsi Negele Branch'
    WHERE username = 'BM' AND role = 'manager';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Dilla branch seed failed: %', SQLERRM;
END $$;

-- 4. Create index on branch for fast filtering
CREATE INDEX IF NOT EXISTS idx_staff_users_branch ON public.staff_users(branch);

-- 5. Add branch column to activity_logs for direct filtering (idempotent)
ALTER TABLE public.activity_logs
ADD COLUMN IF NOT EXISTS branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch';

-- 6. Backfill activity_logs branch from staff_users
DO $$
BEGIN
    UPDATE public.activity_logs al
    SET branch = su.branch
    FROM public.staff_users su
    WHERE al.username ILIKE su.username
      AND (al.branch IS NULL OR al.branch = '' OR al.branch = 'Arsi Negele Branch');
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'activity_logs branch backfill failed: %', SQLERRM;
END $$;

-- 7. Create index on activity_logs branch
CREATE INDEX IF NOT EXISTS idx_activity_logs_branch ON public.activity_logs(branch);

-- 8. Add branch to activity_approvals for fast filtering (idempotent)
ALTER TABLE public.activity_approvals
ADD COLUMN IF NOT EXISTS branch TEXT NOT NULL DEFAULT 'Arsi Negele Branch';

-- 9. Backfill activity_approvals branch from staff_users
DO $$
BEGIN
    UPDATE public.activity_approvals aa
    SET branch = su.branch
    FROM public.staff_users su
    WHERE aa.username ILIKE su.username
      AND (aa.branch IS NULL OR aa.branch = '' OR aa.branch = 'Arsi Negele Branch');
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'activity_approvals branch backfill failed: %', SQLERRM;
END $$;

CREATE INDEX IF NOT EXISTS idx_activity_approvals_branch ON public.activity_approvals(branch);
