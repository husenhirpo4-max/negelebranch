-- ============================================================
-- PLAN MODULE: LIVE EMPLOYEE POSITION LINK
-- Updates v_individual_plan to join staff_users for live position
-- Adds v_employee_individual_plan: per-employee cascaded plan view
-- Ensures cascade lookup always uses staff_users.position as source
-- ============================================================

-- 1. Recreate v_individual_plan (unchanged — position-based, used by hussienh view)
CREATE OR REPLACE VIEW public.v_individual_plan AS
SELECT
    bp.id AS plan_id,
    bp.branch_name,
    bp.plan_period,
    bp.indicator_name,
    bp.indicator_category,
    bp.indicator_order,
    bp.cascade_indicator_key,
    bp.is_percentage,
    bp.july_value,
    bp.august_value,
    bp.september_value,
    bp.october_value,
    bp.november_value,
    bp.december_value,
    bp.january_value,
    bp.february_value,
    bp.march_value,
    bp.april_value,
    bp.may_value,
    bp.june_value,
    pcr.indicator_key,
    pcr.indicator_display_name AS cascade_indicator_display,
    pcr.position_title,
    pcr.cascade_percentage,
    ROUND(COALESCE(bp.july_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_july,
    ROUND(COALESCE(bp.august_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_august,
    ROUND(COALESCE(bp.september_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_september,
    ROUND(COALESCE(bp.october_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_october,
    ROUND(COALESCE(bp.november_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_november,
    ROUND(COALESCE(bp.december_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_december,
    ROUND(COALESCE(bp.january_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_january,
    ROUND(COALESCE(bp.february_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_february,
    ROUND(COALESCE(bp.march_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_march,
    ROUND(COALESCE(bp.april_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_april,
    ROUND(COALESCE(bp.may_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_may,
    ROUND(COALESCE(bp.june_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_june
FROM public.branch_plans bp
JOIN public.plan_cascade_rules pcr
    ON bp.cascade_indicator_key = pcr.indicator_key
    AND bp.plan_period = pcr.plan_period
    AND pcr.is_active = true
WHERE bp.branch_name = 'Arsi Negele Branch';

GRANT SELECT ON public.v_individual_plan TO public;

-- 2. Create v_employee_individual_plan: joins staff_users.position → cascade rules → branch_plans
-- This is the authoritative employee self-view: position comes ONLY from staff_users
DROP VIEW IF EXISTS public.v_employee_individual_plan;
CREATE VIEW public.v_employee_individual_plan AS
SELECT
    su.id AS employee_db_id,
    su.username AS employee_username,
    su.full_name AS employee_name,
    su.staff_id,
    su.position AS raw_position,
    su.branch AS employee_branch,
    su.phone AS contact,
    -- Normalize position to match cascade rule position_title
    public.normalize_position_for_cascade(su.position) AS normalized_position,
    bp.id AS plan_id,
    bp.plan_period,
    bp.indicator_name,
    bp.indicator_category,
    bp.indicator_order,
    bp.cascade_indicator_key,
    bp.is_percentage,
    bp.july_value,
    bp.august_value,
    bp.september_value,
    bp.october_value,
    bp.november_value,
    bp.december_value,
    bp.january_value,
    bp.february_value,
    bp.march_value,
    bp.april_value,
    bp.may_value,
    bp.june_value,
    pcr.indicator_key,
    pcr.indicator_display_name AS cascade_indicator_display,
    pcr.position_title,
    pcr.cascade_percentage,
    ROUND(COALESCE(bp.july_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_july,
    ROUND(COALESCE(bp.august_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_august,
    ROUND(COALESCE(bp.september_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_september,
    ROUND(COALESCE(bp.october_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_october,
    ROUND(COALESCE(bp.november_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_november,
    ROUND(COALESCE(bp.december_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_december,
    ROUND(COALESCE(bp.january_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_january,
    ROUND(COALESCE(bp.february_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_february,
    ROUND(COALESCE(bp.march_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_march,
    ROUND(COALESCE(bp.april_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_april,
    ROUND(COALESCE(bp.may_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_may,
    ROUND(COALESCE(bp.june_value, 0) * COALESCE(pcr.cascade_percentage, 0) / 100, 2) AS ind_june
FROM public.staff_users su
JOIN public.branch_plans bp
    ON bp.branch_name = 'Arsi Negele Branch'
JOIN public.plan_cascade_rules pcr
    ON bp.cascade_indicator_key = pcr.indicator_key
    AND bp.plan_period = pcr.plan_period
    AND pcr.is_active = true
    AND pcr.position_title = public.normalize_position_for_cascade(su.position)
WHERE su.branch ILIKE '%arsi negele%'
  AND su.is_active = true
  AND su.deleted_at IS NULL
  AND bp.cascade_indicator_key IS NOT NULL
  AND bp.cascade_indicator_key != '';

GRANT SELECT ON public.v_employee_individual_plan TO public;

-- 3. Function: get employee's live position from staff_users by username
CREATE OR REPLACE FUNCTION public.get_employee_position_by_username(p_username TEXT)
RETURNS TABLE(
    employee_username TEXT,
    employee_name TEXT,
    staff_id TEXT,
    raw_position TEXT,
    normalized_position TEXT,
    branch TEXT,
    contact TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
AS $$
SELECT
    su.username,
    su.full_name,
    su.staff_id,
    su.position,
    public.normalize_position_for_cascade(su.position),
    su.branch,
    su.phone
FROM public.staff_users su
WHERE su.username ILIKE p_username
  AND su.is_active = true
  AND su.deleted_at IS NULL
LIMIT 1;
$$;

-- 4. Ensure normalize_position_for_cascade handles all known position variants
CREATE OR REPLACE FUNCTION public.normalize_position_for_cascade(raw_position TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
SELECT CASE
    WHEN raw_position IS NULL OR TRIM(raw_position) = '' THEN NULL
    WHEN raw_position ILIKE '%branch manager%' OR UPPER(TRIM(raw_position)) = 'BM' THEN 'Branch Manager'
    WHEN (raw_position ILIKE '%business%' AND raw_position ILIKE '%customer%')
      OR UPPER(TRIM(raw_position)) = 'BCSM'
      OR raw_position ILIKE '%customer service manager%' THEN 'Business & Customer Service Manager'
    WHEN raw_position ILIKE '%operations manager%' OR UPPER(TRIM(raw_position)) = 'OM' THEN 'Operations Manager'
    WHEN raw_position ILIKE '%relationship officer%' OR UPPER(TRIM(raw_position)) = 'RO' THEN 'Relationship Officer'
    WHEN raw_position ILIKE '%customer service officer%' OR UPPER(TRIM(raw_position)) = 'CSO' THEN 'Customer Service Officer'
    ELSE raw_position
END
$$;
