-- ============================================================
-- habamb: Change displayed role to Area Manager
-- Role stays 'director' for all permission/access logic.
-- Only the full_name display label is updated.
-- ============================================================

-- Update habamb full_name to 'Area Manager' for display purposes
UPDATE public.staff_users
SET full_name  = 'Area Manager',
    updated_at = now()
WHERE username ILIKE 'habamb';
