-- Migration: Activity validation rules, placements and backend enforcement
-- Extends existing public.activity_types (no new tables).

-- 1. Rule + placement columns on activity_types
ALTER TABLE public.activity_types
  ADD COLUMN IF NOT EXISTS validation_rules jsonb NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE public.activity_types
  ADD COLUMN IF NOT EXISTS placements jsonb NOT NULL DEFAULT
  '{"employee_form": true, "daily_report": true, "kpi_report": true, "dashboard": true, "export": true}'::jsonb;

-- 2. Storage for submitted custom activity values (historical rows stay NULL)
ALTER TABLE public.activity_logs
  ADD COLUMN IF NOT EXISTS custom_activities jsonb DEFAULT NULL;

-- 3. Rule shape validation on activity_types (rejects malformed rules)
CREATE OR REPLACE FUNCTION public.validate_activity_type_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  r jsonb := COALESCE(NEW.validation_rules, '{}'::jsonb);
  v_type text := COALESCE(r->>'input_type', 'whole_number');
  v_min numeric;
  v_max numeric;
BEGIN
  IF jsonb_typeof(r) <> 'object' THEN
    RAISE EXCEPTION 'validation_rules must be a JSON object';
  END IF;
  IF v_type NOT IN ('whole_number', 'decimal', 'text', 'date') THEN
    RAISE EXCEPTION 'Invalid input_type: %', v_type;
  END IF;
  IF COALESCE(r->>'duplicate_policy', 'allow') NOT IN ('allow', 'prevent') THEN
    RAISE EXCEPTION 'Invalid duplicate_policy';
  END IF;
  IF r ? 'min_value' AND r->>'min_value' IS NOT NULL AND r->>'min_value' <> '' THEN
    v_min := (r->>'min_value')::numeric;
  END IF;
  IF r ? 'max_value' AND r->>'max_value' IS NOT NULL AND r->>'max_value' <> '' THEN
    v_max := (r->>'max_value')::numeric;
  END IF;
  IF v_min IS NOT NULL AND v_max IS NOT NULL AND v_min > v_max THEN
    RAISE EXCEPTION 'min_value cannot be greater than max_value';
  END IF;
  IF NEW.placements IS NULL OR jsonb_typeof(NEW.placements) <> 'object' THEN
    NEW.placements := '{"employee_form": true, "daily_report": true, "kpi_report": true, "dashboard": true, "export": true}'::jsonb;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_activity_type_rules ON public.activity_types;
CREATE TRIGGER trg_validate_activity_type_rules
  BEFORE INSERT OR UPDATE ON public.activity_types
  FOR EACH ROW EXECUTE FUNCTION public.validate_activity_type_rules();

-- 4. Backend enforcement of rules on submissions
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
  -- On update, only re-validate when the custom values actually changed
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

DROP TRIGGER IF EXISTS trg_enforce_custom_activity_rules ON public.activity_logs;
CREATE TRIGGER trg_enforce_custom_activity_rules
  BEFORE INSERT OR UPDATE ON public.activity_logs
  FOR EACH ROW EXECUTE FUNCTION public.enforce_custom_activity_rules();

-- 5. Amendment log: keep a snapshot of rules changes (existing table)
ALTER TABLE public.activity_amendment_log
  ADD COLUMN IF NOT EXISTS old_rules jsonb DEFAULT NULL;
ALTER TABLE public.activity_amendment_log
  ADD COLUMN IF NOT EXISTS new_rules jsonb DEFAULT NULL;
