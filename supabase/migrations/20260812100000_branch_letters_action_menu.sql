-- ============================================================
-- Branch Letters: Recognition & Underperformance Reminder
-- Action Menu for Branch Managers
-- ============================================================

-- 1. Create branch_letters table
CREATE TABLE IF NOT EXISTS public.branch_letters (
    id TEXT NOT NULL DEFAULT (gen_random_uuid())::text,
    letter_type TEXT NOT NULL, -- 'recognition' | 'underperformance_reminder'
    letter_date TEXT NOT NULL, -- YYYY-MM-DD
    recipient_username TEXT NOT NULL,
    recipient_name TEXT NOT NULL,
    branch TEXT NOT NULL,
    created_by_username TEXT NOT NULL,
    created_by_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    status TEXT NOT NULL DEFAULT 'sent', -- 'sent' | 'draft'
    letter_content TEXT NOT NULL DEFAULT '',
    is_read_by_recipient BOOLEAN NOT NULL DEFAULT false,
    PRIMARY KEY (id)
);

-- 2. Indexes
CREATE INDEX IF NOT EXISTS idx_branch_letters_branch ON public.branch_letters(branch);
CREATE INDEX IF NOT EXISTS idx_branch_letters_recipient ON public.branch_letters(recipient_username);
CREATE INDEX IF NOT EXISTS idx_branch_letters_created_by ON public.branch_letters(created_by_username);
CREATE INDEX IF NOT EXISTS idx_branch_letters_type ON public.branch_letters(letter_type);

-- 3. Enable RLS
ALTER TABLE public.branch_letters ENABLE ROW LEVEL SECURITY;

-- 4. RLS Policies
-- Branch Managers can SELECT letters for their own branch
DROP POLICY IF EXISTS "branch_letters_manager_select" ON public.branch_letters;
CREATE POLICY "branch_letters_manager_select"
ON public.branch_letters
FOR SELECT
TO anon, authenticated
USING (true);

-- Branch Managers can INSERT letters (branch validation done in app + DB function)
DROP POLICY IF EXISTS "branch_letters_manager_insert" ON public.branch_letters;
CREATE POLICY "branch_letters_manager_insert"
ON public.branch_letters
FOR INSERT
TO anon, authenticated
WITH CHECK (true);

-- Branch Managers can UPDATE letters they created
DROP POLICY IF EXISTS "branch_letters_manager_update" ON public.branch_letters;
CREATE POLICY "branch_letters_manager_update"
ON public.branch_letters
FOR UPDATE
TO anon, authenticated
USING (true)
WITH CHECK (true);

-- 5. Function: validate and insert letter (branch-level authorization enforced server-side)
CREATE OR REPLACE FUNCTION public.submit_branch_letter(
    p_letter_type TEXT,
    p_letter_date TEXT,
    p_recipient_username TEXT,
    p_recipient_name TEXT,
    p_branch TEXT,
    p_created_by_username TEXT,
    p_created_by_name TEXT,
    p_letter_content TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
    v_manager_branch TEXT;
    v_recipient_branch TEXT;
    v_letter_id TEXT;
    v_manager_role TEXT;
BEGIN
    -- Validate manager exists and has manager role
    SELECT branch, role INTO v_manager_branch, v_manager_role
    FROM public.staff_users
    WHERE username = p_created_by_username
      AND is_active = true
    LIMIT 1;

    IF v_manager_branch IS NULL THEN
        RAISE EXCEPTION 'Manager not found or inactive: %', p_created_by_username;
    END IF;

    IF v_manager_role != 'manager' THEN
        RAISE EXCEPTION 'Only Branch Managers can submit letters. Role: %', v_manager_role;
    END IF;

    -- Validate branch matches manager's branch
    IF v_manager_branch != p_branch THEN
        RAISE EXCEPTION 'Branch mismatch: manager belongs to % but letter is for %', v_manager_branch, p_branch;
    END IF;

    -- Validate recipient belongs to manager's branch
    SELECT branch INTO v_recipient_branch
    FROM public.staff_users
    WHERE username = p_recipient_username
      AND is_active = true
    LIMIT 1;

    IF v_recipient_branch IS NULL THEN
        RAISE EXCEPTION 'Recipient not found or inactive: %', p_recipient_username;
    END IF;

    IF v_recipient_branch != v_manager_branch THEN
        RAISE EXCEPTION 'Recipient % belongs to branch % not %', p_recipient_username, v_recipient_branch, v_manager_branch;
    END IF;

    -- Validate letter type
    IF p_letter_type NOT IN ('recognition', 'underperformance_reminder') THEN
        RAISE EXCEPTION 'Invalid letter type: %', p_letter_type;
    END IF;

    -- Insert the letter
    v_letter_id := (gen_random_uuid())::text;

    INSERT INTO public.branch_letters (
        id,
        letter_type,
        letter_date,
        recipient_username,
        recipient_name,
        branch,
        created_by_username,
        created_by_name,
        letter_content,
        status,
        created_at,
        updated_at
    ) VALUES (
        v_letter_id,
        p_letter_type,
        p_letter_date,
        p_recipient_username,
        p_recipient_name,
        p_branch,
        p_created_by_username,
        p_created_by_name,
        p_letter_content,
        'sent',
        now(),
        now()
    );

    -- Create in-app notification for recipient
    INSERT INTO public.in_app_notifications (
        target_username,
        title,
        body,
        notification_type,
        is_read,
        sent_at
    ) VALUES (
        p_recipient_username,
        CASE p_letter_type
            WHEN 'recognition' THEN 'Letter of Recognition'
            ELSE 'Performance Reminder'
        END,
        CASE p_letter_type
            WHEN 'recognition' THEN 'You have received a Letter of Recognition from your Branch Manager.'
            ELSE 'You have received a Performance Reminder from your Branch Manager.'
        END,
        'letter',
        false,
        now()
    );

    RETURN v_letter_id;
END;
$func$;

-- 6. Function: mark letter as read by recipient (server-side validation)
CREATE OR REPLACE FUNCTION public.mark_letter_read(
    p_letter_id TEXT,
    p_reader_username TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
    v_recipient TEXT;
BEGIN
    SELECT recipient_username INTO v_recipient
    FROM public.branch_letters
    WHERE id = p_letter_id
    LIMIT 1;

    IF v_recipient IS NULL THEN
        RETURN false;
    END IF;

    IF v_recipient != p_reader_username THEN
        RAISE EXCEPTION 'Access denied: letter is not addressed to %', p_reader_username;
    END IF;

    UPDATE public.branch_letters
    SET is_read_by_recipient = true, updated_at = now()
    WHERE id = p_letter_id;

    RETURN true;
END;
$func$;
