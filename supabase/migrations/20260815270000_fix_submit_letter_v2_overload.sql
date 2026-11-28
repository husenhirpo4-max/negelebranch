-- ============================================================
-- Fix: "function name public.submit_branch_letter_v2 is not unique"
-- Drop ALL overloads of submit_branch_letter_v2 (and related RPCs)
-- before recreating with the correct signature.
-- ============================================================

-- ─── 1. DROP ALL OVERLOADS OF submit_branch_letter_v2 ────────────────────────
-- PostgreSQL cannot CREATE OR REPLACE when multiple overloads exist.
-- Cascade drops dependent objects (grants, etc.) safely.

DO $$ BEGIN
  -- Drop every known overload by argument list
  DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'submit_branch_letter_v2 drop: %', SQLERRM;
END $$;

-- Also drop update/delete overloads to avoid similar issues
DO $$ BEGIN
  DROP FUNCTION IF EXISTS public.update_branch_letter(TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.update_branch_letter(TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.update_branch_letter(TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.update_branch_letter(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) CASCADE;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'update_branch_letter drop: %', SQLERRM;
END $$;

DO $$ BEGIN
  DROP FUNCTION IF EXISTS public.delete_branch_letter(TEXT, TEXT) CASCADE;
  DROP FUNCTION IF EXISTS public.delete_branch_letter(TEXT, TEXT, TEXT) CASCADE;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'delete_branch_letter drop: %', SQLERRM;
END $$;

-- ─── 2. ENSURE branch_letters HAS ALL REQUIRED COLUMNS ───────────────────────

ALTER TABLE public.branch_letters ADD COLUMN IF NOT EXISTS signature_url TEXT;
ALTER TABLE public.branch_letters ADD COLUMN IF NOT EXISTS signature_storage_path TEXT;
ALTER TABLE public.branch_letters ADD COLUMN IF NOT EXISTS signature_snapshot_url TEXT;
ALTER TABLE public.branch_letters ADD COLUMN IF NOT EXISTS submitted_by_profile_id TEXT;

-- ─── 3. RECREATE submit_branch_letter_v2 ─────────────────────────────────────

CREATE OR REPLACE FUNCTION public.submit_branch_letter_v2(
  p_letter_type            TEXT,
  p_letter_date            TEXT,
  p_branch                 TEXT,
  p_created_by_username    TEXT,
  p_created_by_name        TEXT,
  p_letter_content         TEXT,
  p_to_employee_id         TEXT    DEFAULT NULL,
  p_to_employee_name       TEXT    DEFAULT NULL,
  p_signature_url          TEXT    DEFAULT NULL,
  p_signature_storage_path TEXT    DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_letter_id              TEXT;
  v_submitter_id           TEXT;
  v_submitter_branch       TEXT;
  v_submitter_role         TEXT;
  v_area_manager_username  TEXT;
  v_area_manager_name      TEXT;
  v_duplicate_count        INT;
  v_emp                    RECORD;
  v_recipient_count        INT := 0;
  v_reminder_number        INT := 1;
  v_valid_types            TEXT[] := ARRAY[
    'recognition',
    'underperformance_reminder',
    'failure_to_submit_report',
    'false_reports',
    'low_engagement'
  ];
BEGIN
  -- Get submitter info
  SELECT id, branch, role
    INTO v_submitter_id, v_submitter_branch, v_submitter_role
  FROM public.staff_users
  WHERE username = p_created_by_username
    AND is_active = true
  LIMIT 1;

  IF v_submitter_id IS NULL THEN
    RAISE EXCEPTION 'User not found or inactive: %', p_created_by_username;
  END IF;

  -- Authorization: must be manager OR super_admin
  IF v_submitter_role NOT IN ('manager', 'super_admin') THEN
    RAISE EXCEPTION 'Only Branch Managers can submit letters. Role: %', v_submitter_role;
  END IF;

  -- Branch isolation: profile branch must match target branch
  IF v_submitter_branch != p_branch THEN
    RAISE EXCEPTION
      'Branch authorization failed: % is authorized for % only, not %',
      p_created_by_username, v_submitter_branch, p_branch;
  END IF;

  -- Validate letter type
  IF NOT (p_letter_type = ANY(v_valid_types)) THEN
    RAISE EXCEPTION 'Invalid letter type: %', p_letter_type;
  END IF;

  -- Duplicate check: same submitter, type, date, branch within 30s
  SELECT COUNT(*) INTO v_duplicate_count
  FROM public.branch_letters
  WHERE created_by_username = p_created_by_username
    AND letter_type         = p_letter_type
    AND letter_date         = p_letter_date
    AND branch              = p_branch
    AND created_at          > NOW() - INTERVAL '30 seconds';

  IF v_duplicate_count > 0 THEN
    RAISE EXCEPTION 'Duplicate submission detected. Please wait before submitting again.';
  END IF;

  -- Reminder number (non-recognition letters only)
  IF p_letter_type != 'recognition' AND p_to_employee_id IS NOT NULL THEN
    SELECT COUNT(*) + 1 INTO v_reminder_number
    FROM public.branch_letters
    WHERE to_employee_id = p_to_employee_id
      AND letter_type    = p_letter_type
      AND branch         = p_branch
      AND status         = 'sent';
  END IF;

  -- Count recipients
  SELECT COUNT(*) INTO v_recipient_count
  FROM public.staff_users
  WHERE branch   = p_branch
    AND role     NOT IN ('manager', 'super_admin', 'director', 'area_manager')
    AND username != p_created_by_username
    AND is_active = true;

  -- Insert letter (signature saved atomically)
  INSERT INTO public.branch_letters (
    letter_type,
    letter_date,
    branch,
    created_by_username,
    created_by_name,
    letter_content,
    status,
    to_employee_id,
    to_employee_name,
    recipient_count,
    recipient_username,
    recipient_name,
    reminder_number,
    signature_url,
    signature_storage_path,
    signature_snapshot_url,
    submitted_by_profile_id
  ) VALUES (
    p_letter_type,
    p_letter_date,
    p_branch,
    p_created_by_username,
    p_created_by_name,
    p_letter_content,
    'sent',
    p_to_employee_id,
    p_to_employee_name,
    v_recipient_count + 1,
    COALESCE(p_to_employee_id, ''),
    COALESCE(p_to_employee_name, ''),
    v_reminder_number,
    p_signature_url,
    p_signature_storage_path,
    p_signature_url,
    v_submitter_id
  )
  RETURNING id INTO v_letter_id;

  -- Find area manager for this branch
  SELECT username, full_name
    INTO v_area_manager_username, v_area_manager_name
  FROM public.staff_users
  WHERE role = 'area_manager'
    AND is_active = true
  LIMIT 1;

  -- Distribute to all active branch employees (excluding submitter)
  FOR v_emp IN
    SELECT id, username, full_name, role
    FROM public.staff_users
    WHERE branch   = p_branch
      AND role     NOT IN ('manager', 'super_admin', 'director', 'area_manager')
      AND username != p_created_by_username
      AND is_active = true
  LOOP
    INSERT INTO public.letter_recipients (
      letter_id,
      recipient_username,
      recipient_name,
      recipient_role,
      branch,
      delivery_status,
      delivered_at
    ) VALUES (
      v_letter_id,
      v_emp.username,
      v_emp.full_name,
      v_emp.role,
      p_branch,
      'delivered',
      NOW()
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO public.in_app_notifications (
      target_username,
      title,
      body,
      notification_type,
      is_read,
      sent_at
    ) VALUES (
      v_emp.username,
      CASE p_letter_type
        WHEN 'recognition'               THEN 'Recognition Letter'
        WHEN 'underperformance_reminder' THEN 'Underperformance Reminder'
        WHEN 'failure_to_submit_report'  THEN 'Reminder: Failure to Submit Report'
        WHEN 'false_reports'             THEN 'Reminder: False Reports'
        WHEN 'low_engagement'            THEN 'Reminder: Low Engagement'
        ELSE 'Official Letter'
      END,
      'You have received an official letter from ' || p_created_by_name,
      'letter',
      FALSE,
      NOW()
    );
  END LOOP;

  -- Add area manager as CC recipient
  IF v_area_manager_username IS NOT NULL THEN
    INSERT INTO public.letter_recipients (
      letter_id,
      recipient_username,
      recipient_name,
      recipient_role,
      branch,
      delivery_status,
      delivered_at
    ) VALUES (
      v_letter_id,
      v_area_manager_username,
      v_area_manager_name,
      'area_manager',
      p_branch,
      'delivered',
      NOW()
    )
    ON CONFLICT DO NOTHING;
  END IF;

  RETURN v_letter_id;
END;
$func$;

GRANT EXECUTE ON FUNCTION public.submit_branch_letter_v2(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;

-- ─── 4. RECREATE update_branch_letter ────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.update_branch_letter(
  p_letter_id        TEXT,
  p_manager_username TEXT,
  p_letter_content   TEXT,
  p_letter_date      TEXT DEFAULT NULL,
  p_to_employee_name TEXT DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_letter_branch   TEXT;
  v_manager_branch  TEXT;
  v_manager_role    TEXT;
BEGIN
  SELECT branch INTO v_letter_branch
  FROM public.branch_letters
  WHERE id = p_letter_id
  LIMIT 1;

  IF v_letter_branch IS NULL THEN
    RAISE EXCEPTION 'Letter not found: %', p_letter_id;
  END IF;

  SELECT branch, role INTO v_manager_branch, v_manager_role
  FROM public.staff_users
  WHERE username = p_manager_username AND is_active = true
  LIMIT 1;

  IF v_manager_branch IS NULL THEN
    RAISE EXCEPTION 'Manager not found: %', p_manager_username;
  END IF;

  IF v_manager_role NOT IN ('manager', 'super_admin') THEN
    RAISE EXCEPTION 'Only Branch Managers can edit letters';
  END IF;

  IF v_manager_branch != v_letter_branch THEN
    RAISE EXCEPTION 'Branch authorization failed: cannot edit letters from another branch';
  END IF;

  UPDATE public.branch_letters
  SET
    letter_content   = p_letter_content,
    letter_date      = COALESCE(p_letter_date, letter_date),
    to_employee_name = COALESCE(p_to_employee_name, to_employee_name),
    updated_at       = NOW()
  WHERE id = p_letter_id;

  RETURN TRUE;
END;
$func$;

GRANT EXECUTE ON FUNCTION public.update_branch_letter(TEXT, TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;

-- ─── 5. RECREATE delete_branch_letter ────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.delete_branch_letter(
  p_letter_id        TEXT,
  p_manager_username TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $func$
DECLARE
  v_letter_branch  TEXT;
  v_manager_branch TEXT;
  v_manager_role   TEXT;
BEGIN
  SELECT branch INTO v_letter_branch
  FROM public.branch_letters
  WHERE id = p_letter_id
  LIMIT 1;

  IF v_letter_branch IS NULL THEN
    RAISE EXCEPTION 'Letter not found: %', p_letter_id;
  END IF;

  SELECT branch, role INTO v_manager_branch, v_manager_role
  FROM public.staff_users
  WHERE username = p_manager_username AND is_active = true
  LIMIT 1;

  IF v_manager_branch IS NULL THEN
    RAISE EXCEPTION 'Manager not found: %', p_manager_username;
  END IF;

  IF v_manager_role NOT IN ('manager', 'super_admin') THEN
    RAISE EXCEPTION 'Only Branch Managers can delete letters';
  END IF;

  IF v_manager_branch != v_letter_branch THEN
    RAISE EXCEPTION 'Branch authorization failed: cannot delete letters from another branch';
  END IF;

  DELETE FROM public.letter_recipients WHERE letter_id = p_letter_id;
  DELETE FROM public.branch_letters WHERE id = p_letter_id;

  RETURN TRUE;
END;
$func$;

GRANT EXECUTE ON FUNCTION public.delete_branch_letter(TEXT, TEXT) TO anon, authenticated;

-- ─── 6. STORAGE RLS — letter-signatures bucket ───────────────────────────────

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'letter-signatures',
  'letter-signatures',
  true,
  10485760,
  ARRAY['image/png', 'image/jpeg', 'image/webp', 'image/gif']
)
ON CONFLICT (id) DO UPDATE SET
  public          = true,
  file_size_limit = 10485760;

DO $$ BEGIN
  DROP POLICY IF EXISTS "letter_signatures_insert"  ON storage.objects;
  DROP POLICY IF EXISTS "letter_signatures_select"  ON storage.objects;
  DROP POLICY IF EXISTS "letter_signatures_update"  ON storage.objects;
  DROP POLICY IF EXISTS "letter_signatures_delete"  ON storage.objects;
  DROP POLICY IF EXISTS "letter_signatures_upload"  ON storage.objects;
  DROP POLICY IF EXISTS "letter_signatures_read"    ON storage.objects;
  DROP POLICY IF EXISTS "letter_signatures_all"     ON storage.objects;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

CREATE POLICY "letter_signatures_insert"
ON storage.objects FOR INSERT TO public
WITH CHECK (bucket_id = 'letter-signatures');

CREATE POLICY "letter_signatures_select"
ON storage.objects FOR SELECT TO public
USING (bucket_id = 'letter-signatures');

CREATE POLICY "letter_signatures_update"
ON storage.objects FOR UPDATE TO public
USING (bucket_id = 'letter-signatures')
WITH CHECK (bucket_id = 'letter-signatures');

CREATE POLICY "letter_signatures_delete"
ON storage.objects FOR DELETE TO public
USING (bucket_id = 'letter-signatures');

-- ─── 7. branch_letters + letter_recipients RLS ───────────────────────────────

DO $$ BEGIN
  DROP POLICY IF EXISTS "branch_letters_open"           ON public.branch_letters;
  DROP POLICY IF EXISTS "branch_letters_manager_select" ON public.branch_letters;
  DROP POLICY IF EXISTS "branch_letters_manager_insert" ON public.branch_letters;
  DROP POLICY IF EXISTS "branch_letters_manager_update" ON public.branch_letters;
  DROP POLICY IF EXISTS "branch_letters_manager_delete" ON public.branch_letters;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

ALTER TABLE public.branch_letters ENABLE ROW LEVEL SECURITY;

CREATE POLICY "branch_letters_open"
ON public.branch_letters FOR ALL
TO anon, authenticated
USING (true)
WITH CHECK (true);

DO $$ BEGIN
  DROP POLICY IF EXISTS "letter_recipients_open" ON public.letter_recipients;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

ALTER TABLE public.letter_recipients ENABLE ROW LEVEL SECURITY;

CREATE POLICY "letter_recipients_open"
ON public.letter_recipients FOR ALL
TO anon, authenticated
USING (true)
WITH CHECK (true);
