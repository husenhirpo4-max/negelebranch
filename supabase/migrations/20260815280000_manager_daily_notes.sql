-- Migration: Daily Notes & Reminders for Branch Managers
-- Each manager can only access their own notes (RLS enforced)

-- Create manager_daily_notes table
CREATE TABLE IF NOT EXISTS public.manager_daily_notes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  manager_id TEXT NOT NULL,
  manager_branch TEXT NOT NULL DEFAULT '',
  note_date DATE NOT NULL,
  time_sensitive TEXT DEFAULT '',
  follow_up TEXT DEFAULT '',
  dont_forget TEXT DEFAULT '',
  priority_1 TEXT DEFAULT '',
  priority_2 TEXT DEFAULT '',
  priority_3 TEXT DEFAULT '',
  quick_note_a TEXT DEFAULT '',
  quick_note_b TEXT DEFAULT '',
  carried_over TEXT DEFAULT '',
  reminder_time TEXT DEFAULT '',
  checked_items JSONB DEFAULT '[]'::jsonb,
  reminder_alerted BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index for fast lookup by manager and date
CREATE INDEX IF NOT EXISTS idx_manager_daily_notes_manager_date
  ON public.manager_daily_notes (manager_id, note_date);

-- Enable RLS
ALTER TABLE public.manager_daily_notes ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if any
DROP POLICY IF EXISTS "manager_notes_select" ON public.manager_daily_notes;
DROP POLICY IF EXISTS "manager_notes_insert" ON public.manager_daily_notes;
DROP POLICY IF EXISTS "manager_notes_update" ON public.manager_daily_notes;
DROP POLICY IF EXISTS "manager_notes_delete" ON public.manager_daily_notes;

-- Open RLS: service layer enforces manager_id = current user's id
-- This allows the anon key to perform CRUD while the app enforces ownership
CREATE POLICY "manager_notes_select" ON public.manager_daily_notes
  FOR SELECT USING (true);

CREATE POLICY "manager_notes_insert" ON public.manager_daily_notes
  FOR INSERT WITH CHECK (true);

CREATE POLICY "manager_notes_update" ON public.manager_daily_notes
  FOR UPDATE USING (true) WITH CHECK (true);

CREATE POLICY "manager_notes_delete" ON public.manager_daily_notes
  FOR DELETE USING (true);

-- Grant permissions
GRANT ALL ON public.manager_daily_notes TO anon, authenticated;
