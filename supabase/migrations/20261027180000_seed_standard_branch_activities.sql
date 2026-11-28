-- Migration: Seed the 13 standard activities into activity_types per branch.
-- Root cause: the standard activities are fixed columns on activity_logs and were
-- never rows in activity_types, so the branch activity list showed none of them.
-- Reuses the existing table (no new tables). Idempotent and history-safe.

-- 1. Built-in flag + stable key linking a row to its daily-report field
ALTER TABLE public.activity_types
  ADD COLUMN IF NOT EXISTS is_builtin boolean NOT NULL DEFAULT false;
ALTER TABLE public.activity_types
  ADD COLUMN IF NOT EXISTS field_key text DEFAULT NULL;

-- 2. Replace the old unique index (keyed on the whole branches array) with one
--    that guarantees a name is unique per branch among active rows.
DROP INDEX IF EXISTS public.activity_types_name_branch_unique;
CREATE UNIQUE INDEX IF NOT EXISTS activity_types_builtin_branch_field_unique
  ON public.activity_types ((branches[1]), field_key)
  WHERE is_builtin = true AND field_key IS NOT NULL;

-- 3. Seed the 13 standard activities for every active branch
DO $$
DECLARE
  b record;
  d record;
  v_placements jsonb := '{"employee_form": true, "daily_report": true, "kpi_report": true, "dashboard": true, "export": true}'::jsonb;
BEGIN
  FOR b IN SELECT branch_name FROM public.branches WHERE COALESCE(is_active, true) = true
  LOOP
    FOR d IN
      SELECT * FROM (VALUES
        (1,  'Deposit',               'deposit'),
        (2,  'Cash Collection',       'cash_collection'),
        (3,  'Customer Base',         'customer_base'),
        (4,  'A-Birr Recruitment',    'a_birr_pro_activation'),
        (5,  'A-Birr Activation',     'a_birr_activation'),
        (6,  'Card Recruitment',      'atm_card_activation'),
        (7,  'Card Activation',       'card_activation'),
        (8,  'Biller Recruitment',    'biller_recruitment'),
        (9,  'Biller Activation',     'biller_activation'),
        (10, 'Agent & POS Activations','agent_pos_activation'),
        (11, 'Signature Capture',     'signature_captured'),
        (12, 'E-School Enrollments',  'e_school'),
        (13, 'Transactions',          'transactions')
      ) AS t(ord, nm, fk)
    LOOP
      IF NOT EXISTS (
        SELECT 1 FROM public.activity_types a
        WHERE a.is_builtin = true
          AND a.field_key = d.fk
          AND a.branches @> ARRAY[b.branch_name]
      ) AND NOT EXISTS (
        SELECT 1 FROM public.activity_types a
        WHERE lower(a.name) = lower(d.nm)
          AND a.branches @> ARRAY[b.branch_name]
      ) THEN
        INSERT INTO public.activity_types
          (name, branches, report_type, is_active, created_by, display_order,
           is_builtin, field_key, validation_rules, placements)
        VALUES
          (d.nm, ARRAY[b.branch_name], 'both', true, 'system', d.ord,
           true, d.fk, '{}'::jsonb, v_placements);
      END IF;
    END LOOP;
  END LOOP;
END $$;

-- 4. Custom-activity rule trigger must ignore built-in rows (they are validated
--    by the fixed daily-report fields, not by custom_activities).
CREATE OR REPLACE FUNCTION public.enforce_custom_activity_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  item jsonb;
  t record;
  rules jsonb;
  v_name text;
  v_raw text;
  v_val numeric;
  v_type text;
  v_msg text;
  v_remarks text;
  v_allowed jsonb;
  v_dup int;
BEGIN
  IF NEW.custom_activities IS NULL OR jsonb_typeof(NEW.custom_activities) <> 'array' THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.custom_activities IS NOT DISTINCT FROM OLD.custom_activities THEN
    RETURN NEW;
  END IF;

  FOR item IN SELECT * FROM jsonb_array_elements(NEW.custom_activities)
  LOOP
    v_name := item->>'name';
    v_raw := item->>'value';
    v_remarks := COALESCE(item->>'remarks', '');

    SELECT * INTO t FROM public.activity_types
    WHERE name = v_name
      AND is_active = true
      AND is_builtin = false
      AND branches @> ARRAY[NEW.branch]
    LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Activity "%" is not active for branch %', v_name, NEW.branch;
    END IF;

    rules := COALESCE(t.validation_rules, '{}'::jsonb);
    v_type := COALESCE(rules->>'input_type', 'whole_number');
    v_msg := NULLIF(rules->>'error_message', '');

    IF v_type IN ('whole_number', 'decimal') THEN
      BEGIN
        v_val := v_raw::numeric;
      EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" must be a number', v_name));
      END;
      IF v_type = 'whole_number' AND v_val <> trunc(v_val) THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" must be a whole number', v_name));
      END IF;
      IF v_val = 0 AND COALESCE((rules->>'allow_zero')::boolean, true) = false THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" cannot be zero', v_name));
      END IF;
      IF NULLIF(rules->>'min_value', '') IS NOT NULL AND v_val < (rules->>'min_value')::numeric THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" must be at least %s', v_name, rules->>'min_value'));
      END IF;
      IF NULLIF(rules->>'max_value', '') IS NOT NULL AND v_val > (rules->>'max_value')::numeric THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" must be at most %s', v_name, rules->>'max_value'));
      END IF;
    END IF;

    v_allowed := rules->'allowed_values';
    IF v_allowed IS NOT NULL AND jsonb_typeof(v_allowed) = 'array' AND jsonb_array_length(v_allowed) > 0 THEN
      IF NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements_text(v_allowed) a WHERE a = v_raw
      ) THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" has a value that is not allowed', v_name));
      END IF;
    END IF;

    IF COALESCE((rules->>'remarks_required')::boolean, false) = true AND v_remarks = '' THEN
      IF NULLIF(rules->>'remarks_threshold', '') IS NULL
         OR (v_type IN ('whole_number', 'decimal') AND v_val >= (rules->>'remarks_threshold')::numeric) THEN
        RAISE EXCEPTION '%', COALESCE(
          NULLIF(rules->>'remarks_message', ''),
          format('Remarks are required for "%s"', v_name));
      END IF;
    END IF;

    IF COALESCE(rules->>'duplicate_policy', 'allow') = 'prevent' THEN
      SELECT count(*) INTO v_dup
      FROM public.activity_logs al
      WHERE al.branch = NEW.branch
        AND al.username = NEW.username
        AND al.date = NEW.date
        AND al.id <> NEW.id
        AND al.custom_activities IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM jsonb_array_elements(al.custom_activities) e
          WHERE e->>'name' = v_name
        );
      IF v_dup > 0 THEN
        RAISE EXCEPTION '%', COALESCE(v_msg, format('"%s" was already submitted for this date', v_name));
      END IF;
    END IF;
  END LOOP;

  RETURN NEW;
END;
$$;
