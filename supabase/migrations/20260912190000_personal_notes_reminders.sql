-- Migration: Personal Notes & Personal Reminders + Daily Note Reminder Settings
-- Separate from existing manager_daily_notes (which remains untouched)

-- ─── PERSONAL NOTES ──────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.personal_notes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  manager_id TEXT NOT NULL,
  title TEXT DEFAULT '',
  note_date DATE NOT NULL DEFAULT CURRENT_DATE,
  note TEXT DEFAULT '',
  remark TEXT DEFAULT '',
  additional_note TEXT DEFAULT '',
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_personal_notes_manager_date
  ON public.personal_notes (manager_id, note_date DESC);

ALTER TABLE public.personal_notes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "personal_notes_select" ON public.personal_notes;
DROP POLICY IF EXISTS "personal_notes_insert" ON public.personal_notes;
DROP POLICY IF EXISTS "personal_notes_update" ON public.personal_notes;
DROP POLICY IF EXISTS "personal_notes_delete" ON public.personal_notes;

CREATE POLICY "personal_notes_select" ON public.personal_notes
  FOR SELECT USING (true);
CREATE POLICY "personal_notes_insert" ON public.personal_notes
  FOR INSERT WITH CHECK (true);
CREATE POLICY "personal_notes_update" ON public.personal_notes
  FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "personal_notes_delete" ON public.personal_notes
  FOR DELETE USING (true);

GRANT ALL ON public.personal_notes TO anon, authenticated;

-- ─── PERSONAL REMINDERS ──────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.personal_reminders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  manager_id TEXT NOT NULL,
  what_to_remember TEXT NOT NULL DEFAULT '',
  additional_details TEXT DEFAULT '',
  reminder_date DATE NOT NULL,
  reminder_time TEXT NOT NULL DEFAULT '09:00',
  repeat_type TEXT NOT NULL DEFAULT 'none',
  notification_on BOOLEAN NOT NULL DEFAULT true,
  is_completed BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_personal_reminders_manager_date
  ON public.personal_reminders (manager_id, reminder_date DESC);

ALTER TABLE public.personal_reminders ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "personal_reminders_select" ON public.personal_reminders;
DROP POLICY IF EXISTS "personal_reminders_insert" ON public.personal_reminders;
DROP POLICY IF EXISTS "personal_reminders_update" ON public.personal_reminders;
DROP POLICY IF EXISTS "personal_reminders_delete" ON public.personal_reminders;

CREATE POLICY "personal_reminders_select" ON public.personal_reminders
  FOR SELECT USING (true);
CREATE POLICY "personal_reminders_insert" ON public.personal_reminders
  FOR INSERT WITH CHECK (true);
CREATE POLICY "personal_reminders_update" ON public.personal_reminders
  FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "personal_reminders_delete" ON public.personal_reminders
  FOR DELETE USING (true);

GRANT ALL ON public.personal_reminders TO anon, authenticated;

-- ─── DAILY NOTE REMINDER SETTINGS ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.daily_note_reminder_settings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  manager_id TEXT NOT NULL UNIQUE,
  enabled BOOLEAN NOT NULL DEFAULT true,
  reminder_time TEXT NOT NULL DEFAULT '16:00',
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.daily_note_reminder_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "dnr_settings_select" ON public.daily_note_reminder_settings;
DROP POLICY IF EXISTS "dnr_settings_insert" ON public.daily_note_reminder_settings;
DROP POLICY IF EXISTS "dnr_settings_update" ON public.daily_note_reminder_settings;
DROP POLICY IF EXISTS "dnr_settings_delete" ON public.daily_note_reminder_settings;

CREATE POLICY "dnr_settings_select" ON public.daily_note_reminder_settings
  FOR SELECT USING (true);
CREATE POLICY "dnr_settings_insert" ON public.daily_note_reminder_settings
  FOR INSERT WITH CHECK (true);
CREATE POLICY "dnr_settings_update" ON public.daily_note_reminder_settings
  FOR UPDATE USING (true) WITH CHECK (true);
CREATE POLICY "dnr_settings_delete" ON public.daily_note_reminder_settings
  FOR DELETE USING (true);

GRANT ALL ON public.daily_note_reminder_settings TO anon, authenticated;
