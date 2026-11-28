-- ============================================================
-- Director User: habamb
-- Role: director (All-Branch Management)
-- ============================================================

-- Insert habamb as director user (idempotent)
INSERT INTO public.staff_users (
  id,
  username,
  full_name,
  team,
  role,
  password_hash,
  is_active,
  branch,
  created_at,
  updated_at
)
VALUES (
  (gen_random_uuid())::text,
  'habamb',
  'Director',
  '',
  'director',
  '0000',
  true,
  'Arsi Negele Branch',
  now(),
  now()
)
ON CONFLICT (username) DO UPDATE
  SET role = 'director',
      password_hash = '0000',
      is_active = true,
      full_name = 'Director',
      updated_at = now();
