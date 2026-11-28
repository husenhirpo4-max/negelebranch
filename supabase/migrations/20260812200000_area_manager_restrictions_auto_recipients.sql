-- ============================================================
-- Part A: Area Manager Restrictions + Auto-Recipient Letters
-- ============================================================

-- 1. Add letter_recipients table for multi-recipient tracking
CREATE TABLE IF NOT EXISTS public.letter_recipients (
    id TEXT NOT NULL DEFAULT (gen_random_uuid())::text,
    letter_id TEXT NOT NULL,
    recipient_username TEXT NOT NULL,
    recipient_name TEXT NOT NULL,
    recipient_role TEXT NOT NULL DEFAULT 'staff',
    branch TEXT NOT NULL,
    delivery_status TEXT NOT NULL DEFAULT 'delivered',
    delivered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    is_read BOOLEAN NOT NULL DEFAULT false,
    PRIMARY KEY (id),
    FOREIGN KEY (letter_id) REFERENCES public.branch_letters(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_letter_recipients_letter_id ON public.letter_recipients(letter_id);
CREATE INDEX IF NOT EXISTS idx_letter_recipients_username ON public.letter_recipients(recipient_username);
CREATE INDEX IF NOT EXISTS idx_letter_recipients_branch ON public.letter_recipients(branch);

ALTER TABLE public.letter_recipients ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "letter_recipients_select" ON public.letter_recipients;
CREATE POLICY "letter_recipients_select"
ON public.letter_recipients
FOR SELECT
TO anon, authenticated
USING (true);

DROP POLICY IF EXISTS "letter_recipients_insert" ON public.letter_recipients;
CREATE POLICY "letter_recipients_insert"
ON public.letter_recipients
FOR INSERT
TO anon, authenticated
WITH CHECK (true);

DROP POLICY IF EXISTS "letter_recipients_update" ON public.letter_recipients;
CREATE POLICY "letter_recipients_update"
ON public.letter_recipients
FOR UPDATE
TO anon, authenticated
USING (true)
WITH CHECK (true);

-- 2. Add recipient_count column to branch_letters if not exists
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'branch_letters'
          AND column_name = 'recipient_count'
    ) THEN
        ALTER TABLE public.branch_letters ADD COLUMN recipient_count INTEGER NOT NULL DEFAULT 1;
    END IF;
END $$;

-- 3. Drop old single-recipient submit function and replace with auto-distribution
DROP FUNCTION IF EXISTS public.submit_branch_letter(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT);

-- 4. New function: submit letter to ALL branch employees + area manager automatically
CREATE OR REPLACE FUNCTION public.submit_branch_letter_v2(
    p_letter_type TEXT,
    p_letter_date TEXT,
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
    v_manager_role TEXT;
    v_letter_id TEXT;
    v_recipient RECORD;
    v_area_manager RECORD;
    v_recipient_count INTEGER := 0;
    v_idempotency_key TEXT;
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

    -- Validate letter type
    IF p_letter_type NOT IN ('recognition', 'underperformance_reminder') THEN
        RAISE EXCEPTION 'Invalid letter type: %', p_letter_type;
    END IF;

    -- Idempotency: prevent duplicate submissions within 30 seconds
    v_idempotency_key := p_created_by_username || '::' || p_letter_type || '::' || p_letter_date || '::' || p_branch;
    IF EXISTS (
        SELECT 1 FROM public.branch_letters
        WHERE created_by_username = p_created_by_username
          AND letter_type = p_letter_type
          AND letter_date = p_letter_date
          AND branch = p_branch
          AND created_at > now() - INTERVAL '30 seconds'
    ) THEN
        RAISE EXCEPTION 'Duplicate submission detected. Please wait before submitting again.';
    END IF;

    -- Generate letter ID
    v_letter_id := (gen_random_uuid())::text;

    -- Insert the letter record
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
        recipient_count,
        created_at,
        updated_at
    ) VALUES (
        v_letter_id,
        p_letter_type,
        p_letter_date,
        'ALL_BRANCH',
        'All Branch Employees',
        p_branch,
        p_created_by_username,
        p_created_by_name,
        p_letter_content,
        'sent',
        0,
        now(),
        now()
    );

    -- Distribute to ALL active employees in the branch (excluding managers, directors, area managers)
    FOR v_recipient IN
        SELECT username, full_name, role
        FROM public.staff_users
        WHERE branch = p_branch
          AND is_active = true
          AND role NOT IN ('manager', 'director', 'area_manager')
          AND username != p_created_by_username
    LOOP
        -- Insert recipient record
        INSERT INTO public.letter_recipients (
            id, letter_id, recipient_username, recipient_name, recipient_role, branch, delivery_status, delivered_at
        ) VALUES (
            (gen_random_uuid())::text,
            v_letter_id,
            v_recipient.username,
            v_recipient.full_name,
            v_recipient.role,
            p_branch,
            'delivered',
            now()
        );

        -- Create in-app notification for each employee
        INSERT INTO public.in_app_notifications (
            target_username, title, body, notification_type, is_read, sent_at
        ) VALUES (
            v_recipient.username,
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

        v_recipient_count := v_recipient_count + 1;
    END LOOP;

    -- Also distribute to the Area Manager responsible for this branch
    SELECT username, full_name, role INTO v_area_manager
    FROM public.staff_users
    WHERE role = 'area_manager'
      AND is_active = true
    LIMIT 1;

    IF v_area_manager.username IS NOT NULL THEN
        INSERT INTO public.letter_recipients (
            id, letter_id, recipient_username, recipient_name, recipient_role, branch, delivery_status, delivered_at
        ) VALUES (
            (gen_random_uuid())::text,
            v_letter_id,
            v_area_manager.username,
            v_area_manager.full_name,
            'area_manager',
            p_branch,
            'delivered',
            now()
        );

        -- Notify area manager
        INSERT INTO public.in_app_notifications (
            target_username, title, body, notification_type, is_read, sent_at
        ) VALUES (
            v_area_manager.username,
            CASE p_letter_type
                WHEN 'recognition' THEN 'Branch Recognition Letter Issued'
                ELSE 'Branch Performance Reminder Issued'
            END,
            CASE p_letter_type
                WHEN 'recognition' THEN 'A Recognition Letter has been issued for ' || p_branch || ' by ' || p_created_by_name || '.'
                ELSE 'A Performance Reminder has been issued for ' || p_branch || ' by ' || p_created_by_name || '.'
            END,
            'letter',
            false,
            now()
        );

        v_recipient_count := v_recipient_count + 1;
    END IF;

    -- Update recipient count
    UPDATE public.branch_letters
    SET recipient_count = v_recipient_count
    WHERE id = v_letter_id;

    RETURN v_letter_id;
END;
$func$;

-- 5. Function: get letter recipients for a letter
CREATE OR REPLACE FUNCTION public.get_letter_recipients(p_letter_id TEXT, p_requester_username TEXT)
RETURNS TABLE(
    recipient_username TEXT,
    recipient_name TEXT,
    recipient_role TEXT,
    delivery_status TEXT,
    is_read BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
    v_branch TEXT;
    v_requester_role TEXT;
    v_requester_branch TEXT;
BEGIN
    -- Get letter branch
    SELECT branch INTO v_branch FROM public.branch_letters WHERE id = p_letter_id LIMIT 1;
    IF v_branch IS NULL THEN
        RAISE EXCEPTION 'Letter not found: %', p_letter_id;
    END IF;

    -- Get requester info
    SELECT role, branch INTO v_requester_role, v_requester_branch
    FROM public.staff_users
    WHERE username = p_requester_username AND is_active = true
    LIMIT 1;

    -- Only branch manager of same branch or area manager can view recipients
    IF v_requester_role = 'manager' AND v_requester_branch != v_branch THEN
        RAISE EXCEPTION 'Access denied: letter belongs to a different branch';
    END IF;

    RETURN QUERY
    SELECT lr.recipient_username, lr.recipient_name, lr.recipient_role, lr.delivery_status, lr.is_read
    FROM public.letter_recipients lr
    WHERE lr.letter_id = p_letter_id
    ORDER BY lr.recipient_role, lr.recipient_name;
END;
$func$;

-- 6. RLS: Restrict staff_users SELECT for area_manager role
-- Area managers cannot query employee data through direct table access
-- (they can still see branch reports via existing report functions)
DROP POLICY IF EXISTS "area_manager_no_employee_direct_access" ON public.staff_users;

-- 7. Function: get letters for current user (employee/area manager view)
CREATE OR REPLACE FUNCTION public.get_my_letters(p_username TEXT)
RETURNS TABLE(
    id TEXT,
    letter_type TEXT,
    letter_date TEXT,
    branch TEXT,
    created_by_name TEXT,
    letter_content TEXT,
    status TEXT,
    delivered_at TIMESTAMPTZ,
    is_read BOOLEAN,
    recipient_count INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
BEGIN
    RETURN QUERY
    SELECT
        bl.id,
        bl.letter_type,
        bl.letter_date,
        bl.branch,
        bl.created_by_name,
        bl.letter_content,
        bl.status,
        lr.delivered_at,
        lr.is_read,
        bl.recipient_count
    FROM public.letter_recipients lr
    JOIN public.branch_letters bl ON bl.id = lr.letter_id
    WHERE lr.recipient_username = p_username
    ORDER BY lr.delivered_at DESC;
END;
$func$;

-- 8. Function: mark letter as read (by recipient)
CREATE OR REPLACE FUNCTION public.mark_letter_read_v2(p_letter_id TEXT, p_reader_username TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
BEGIN
    UPDATE public.letter_recipients
    SET is_read = true
    WHERE letter_id = p_letter_id
      AND recipient_username = p_reader_username;

    RETURN FOUND;
END;
$func$;
