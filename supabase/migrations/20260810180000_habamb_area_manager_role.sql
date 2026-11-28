-- Migration: Update habamb role to area_manager (Hawassa & Dilla Area)
-- habamb is NOT a Director — role changed to area_manager
-- All existing permissions and access are preserved via code-level isAreaManager check

DO $$
BEGIN
  -- Update habamb role from director to area_manager
  UPDATE public.staff_users
  SET
    role = 'area_manager',
    full_name = CASE
      WHEN full_name = 'Area Manager' OR full_name = 'Director' OR full_name = 'habamb'
      THEN 'Area Manager'
      ELSE full_name
    END
  WHERE LOWER(username) = 'habamb';

  -- Ensure habamb account is active with correct password
  UPDATE public.staff_users
  SET
    password_hash = '0000',
    is_active = true
  WHERE LOWER(username) = 'habamb';

  -- Insert habamb if not exists
  IF NOT EXISTS (SELECT 1 FROM public.staff_users WHERE LOWER(username) = 'habamb') THEN
    INSERT INTO public.staff_users (
      id, username, password_hash, full_name, role, team, branch, is_active
    ) VALUES (
      gen_random_uuid(),
      'habamb',
      '0000',
      'Area Manager',
      'area_manager',
      'Management',
      'Dilla Branch',
      true
    );
  END IF;
END $$;
