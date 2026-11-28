-- Add manager contact fields (address, phone, email) to branches table
-- These are used to display the branch manager's contact footer on letters

ALTER TABLE public.branches
  ADD COLUMN IF NOT EXISTS manager_address TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS manager_phone   TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS manager_email   TEXT DEFAULT '';

-- Allow super_admin (hussienh) to update these fields
-- The existing RLS on branches already permits super_admin updates,
-- so no new policy is needed — just ensure the columns exist.
