-- Migration: StaffTrack Enhancement – Password Events, Notification Settings, In-App Notifications
-- Timestamp: 20260723125149

-- 1. Password change events table (Branch Manager visibility only — no passwords stored)
CREATE TABLE IF NOT EXISTS public.password_change_events (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL,
  username text NOT NULL,
  full_name text NOT NULL,
  changed_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'Password Changed Successfully'
);

-- 2. Notification settings table — drop and recreate to fix stale schema from prior partial runs
DROP TABLE IF EXISTS public.notification_settings CASCADE;
CREATE TABLE public.notification_settings (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  setting_key text NOT NULL DEFAULT 'daily_reminder',
  reminder_enabled boolean NOT NULL DEFAULT true,
  reminder_time text NOT NULL DEFAULT '19:30',
  reminder_message text NOT NULL DEFAULT 'Reminder: Please complete and submit your daily activity report before the reporting deadline.',
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (setting_key)
);

-- Insert default daily reminder setting
INSERT INTO public.notification_settings (setting_key, reminder_enabled, reminder_time, reminder_message)
VALUES (
  'daily_reminder',
  true,
  '19:30',
  'Reminder: Please complete and submit your daily activity report before the reporting deadline.'
)
ON CONFLICT (setting_key) DO NOTHING;

-- 3. In-app notifications table
CREATE TABLE IF NOT EXISTS public.in_app_notifications (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  target_user_id uuid,
  target_username text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  notification_type text NOT NULL DEFAULT 'reminder',
  is_read boolean NOT NULL DEFAULT false,
  sent_at timestamptz NOT NULL DEFAULT now()
);

-- 4. Notification log (prevents duplicate sends per day)
CREATE TABLE IF NOT EXISTS public.notification_log (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  notification_type text NOT NULL,
  sent_date date NOT NULL,
  sent_at timestamptz NOT NULL DEFAULT now(),
  recipient_count integer NOT NULL DEFAULT 0,
  message text,
  UNIQUE (notification_type, sent_date)
);

-- 5. Add approved_by_name column to activity_approvals if not exists
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'activity_approvals'
      AND column_name = 'approved_by_name'
  ) THEN
    ALTER TABLE public.activity_approvals ADD COLUMN approved_by_name text;
  END IF;
END $$;

-- 6. Enable RLS on new tables
ALTER TABLE public.password_change_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.in_app_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_log ENABLE ROW LEVEL SECURITY;

-- 7. RLS Policies — allow anon/service role full access (app uses anon key with custom auth)
DROP POLICY IF EXISTS "allow_all_password_change_events" ON public.password_change_events;
CREATE POLICY "allow_all_password_change_events"
  ON public.password_change_events FOR ALL
  USING (true)
  WITH CHECK (true);

DROP POLICY IF EXISTS "allow_all_notification_settings" ON public.notification_settings;
CREATE POLICY "allow_all_notification_settings"
  ON public.notification_settings FOR ALL
  USING (true)
  WITH CHECK (true);

DROP POLICY IF EXISTS "allow_all_in_app_notifications" ON public.in_app_notifications;
CREATE POLICY "allow_all_in_app_notifications"
  ON public.in_app_notifications FOR ALL
  USING (true)
  WITH CHECK (true);

DROP POLICY IF EXISTS "allow_all_notification_log" ON public.notification_log;
CREATE POLICY "allow_all_notification_log"
  ON public.notification_log FOR ALL
  USING (true)
  WITH CHECK (true);
