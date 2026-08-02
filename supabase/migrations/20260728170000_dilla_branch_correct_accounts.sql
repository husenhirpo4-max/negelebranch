-- ============================================================
-- Dilla Branch Correct Accounts Migration
-- Fixes usernames (lowercase) and passwords (1211) for all
-- Dilla Branch employees, and adds the correct manager account.
-- Removes any previously inserted incorrect Dilla accounts.
-- ============================================================

DO $$
BEGIN
    -- Remove incorrectly seeded Dilla accounts from previous migration
    -- (wrong usernames: capitalized like RedGir, HabAle, etc.)
    DELETE FROM public.staff_users
    WHERE username IN (
        'RedGir','HenKif','TsiAdi','EmeTab','WolHab','TenZew',
        'MesAga','TisJar','SinKif','TsiTes','HanJem','ChaGar',
        'FitGez','FerFek','HabAle'
    );
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Cleanup of old Dilla accounts failed: %', SQLERRM;
END $$;

-- Insert Dilla Branch Manager with correct username and password
INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
VALUES ('habtamuale', 'Habtamu Alemayehu Ayele', 'Management', 'manager', '4105', 'Dilla Branch', true)
ON CONFLICT (username) DO UPDATE
    SET full_name     = EXCLUDED.full_name,
        team          = EXCLUDED.team,
        role          = EXCLUDED.role,
        password_hash = EXCLUDED.password_hash,
        branch        = EXCLUDED.branch,
        is_active     = EXCLUDED.is_active;

-- Insert all Dilla Branch employees with correct lowercase usernames and password 1211
INSERT INTO public.staff_users (username, full_name, team, role, password_hash, branch, is_active)
VALUES
    ('redgir',  'Rediet Girma Bekele',           'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('henkif',  'Henock Kifle Tesemma',           'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('tsiadi',  'Tsion Adisu Birhanu',            'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('emetab',  'Emebet Tabor Fita',              'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('wolhab',  'Woldeab Habte Woldesenbet',      'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('tenzew',  'Tenagne Zewude Shenekute',       'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('mesaga',  'Meselech Aga Geleta',            'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('tisjar',  'Tise Jara Wako',                 'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('sinkif',  'Sintayehu Kifle Nigbo',          'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('tsites',  'Tsion Teshome Naba',             'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('hanjem',  'Hanan Jemal Shore',              'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('chagar',  'Chala Garomsa Korbu',            'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('fitgez',  'Fitsum Gezahegn Kenate',         'Dilla Team', 'staff', '1211', 'Dilla Branch', true),
    ('ferfek',  'Fereja Fekadu Woldgiorgis',      'Dilla Team', 'staff', '1211', 'Dilla Branch', true)
ON CONFLICT (username) DO UPDATE
    SET full_name     = EXCLUDED.full_name,
        team          = EXCLUDED.team,
        role          = EXCLUDED.role,
        password_hash = EXCLUDED.password_hash,
        branch        = EXCLUDED.branch,
        is_active     = EXCLUDED.is_active;

-- Ensure all Dilla accounts have the correct branch value
UPDATE public.staff_users
SET branch = 'Dilla Branch'
WHERE username IN (
    'habtamuale','redgir','henkif','tsiadi','emetab','wolhab',
    'tenzew','mesaga','tisjar','sinkif','tsites','hanjem',
    'chagar','fitgez','ferfek'
);
