-- ============================================================
-- 1. Update Branch Manager username from 'BM' to 'hussienh'
-- 2. Create active_sessions table for single-session enforcement
-- ============================================================

-- 1. Update Branch Manager username (preserve password and all other data)
UPDATE public.staff_users
SET username = 'hussienh', updated_at = NOW()
WHERE UPPER(username) = UPPER('BM') AND role = 'manager';

-- 2. Create active_sessions table
CREATE TABLE IF NOT EXISTS public.active_sessions (
    id TEXT PRIMARY KEY DEFAULT (gen_random_uuid())::text,
    user_id TEXT NOT NULL,
    session_token TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_active_sessions_user_id ON public.active_sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_active_sessions_token ON public.active_sessions(session_token);

ALTER TABLE public.active_sessions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "active_sessions_open" ON public.active_sessions;
CREATE POLICY "active_sessions_open"
ON public.active_sessions
FOR ALL
TO public
USING (true)
WITH CHECK (true);
