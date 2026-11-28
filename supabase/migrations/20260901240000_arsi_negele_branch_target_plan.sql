-- Migration: Arsi Negele Branch Target Plan Seed
-- Stores the authoritative branch-level targets and cascade percentages
-- for the Arsi Negele Branch FY 2025/26 plan.
-- These are reference values; the dynamic per-individual calculation
-- is performed at runtime by the Flutter scorecard screen.

-- ─── 1. Ensure arsi_negele_branch_targets table exists ──────────────────────
CREATE TABLE IF NOT EXISTS public.arsi_negele_branch_targets (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  fiscal_year           text NOT NULL DEFAULT '2025/26',
  indicator_key         text NOT NULL,
  indicator_display     text NOT NULL,
  branch_target         numeric(18,4) NOT NULL DEFAULT 0,
  bm_pct                numeric(6,4)  NOT NULL DEFAULT 0,
  bcsm_pct              numeric(6,4)  NOT NULL DEFAULT 0,
  om_pct                numeric(6,4)  NOT NULL DEFAULT 0,
  ro_pool_pct           numeric(6,4)  NOT NULL DEFAULT 0,
  cso_pool_pct          numeric(6,4)  NOT NULL DEFAULT 0,
  unit                  text          NOT NULL DEFAULT 'Birr',
  notes                 text,
  created_at            timestamptz   NOT NULL DEFAULT now(),
  updated_at            timestamptz   NOT NULL DEFAULT now(),
  UNIQUE (fiscal_year, indicator_key)
);

-- ─── 2. Enable RLS ───────────────────────────────────────────────────────────
ALTER TABLE public.arsi_negele_branch_targets ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'arsi_negele_branch_targets'
      AND policyname = 'arsi_negele_targets_read'
  ) THEN
    CREATE POLICY arsi_negele_targets_read
      ON public.arsi_negele_branch_targets
      FOR SELECT
      USING (true);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'arsi_negele_branch_targets'
      AND policyname = 'arsi_negele_targets_write'
  ) THEN
    CREATE POLICY arsi_negele_targets_write
      ON public.arsi_negele_branch_targets
      FOR ALL
      USING (
        EXISTS (
          SELECT 1 FROM public.staff_users su
          WHERE su.id = auth.uid()::text
            AND su.role IN ('manager', 'super_admin', 'hussienh')
        )
      );
  END IF;
END;
$$;

-- ─── 3. Seed the Arsi Negele Branch Target Plan ──────────────────────────────
INSERT INTO public.arsi_negele_branch_targets
  (fiscal_year, indicator_key, indicator_display, branch_target,
   bm_pct, bcsm_pct, om_pct, ro_pool_pct, cso_pool_pct, unit, notes)
VALUES
  -- Incremental Retail Conventional Deposit
  ('2025/26', 'incr_retail_conv_deposit',
   'Incremental Retail Conventional Deposit',
   145125.00, 0.30, 0.25, 0.10, 0.10, 0.25, 'Birr',
   'BM 30%, BCSM 25%, OM 10%, RO Pool 10%, CSO Pool 25%'),

  -- Incremental Retail IFB Deposit
  ('2025/26', 'incr_retail_ifb_deposit',
   'Incremental Retail IFB Deposit',
   23496.00, 0.30, 0.25, 0.10, 0.10, 0.25, 'Birr',
   'BM 30%, BCSM 25%, OM 10%, RO Pool 10%, CSO Pool 25%'),

  -- Total Aggregate Retail Deposit
  ('2025/26', 'total_aggregate_retail_deposit',
   'Total Aggregate Retail Deposit',
   168622.00, 0.30, 0.25, 0.10, 0.10, 0.25, 'Birr',
   'Sum of Conv + IFB deposits'),

  -- Conventional Retail Growth (< 20M Threshold)
  ('2025/26', 'conv_retail_growth_lt20m',
   'Conventional Retail Growth (< 20M Threshold)',
   145125.00, 0.30, 0.25, 0.10, 0.10, 0.25, 'Birr',
   'Same allocation as Incr. Retail Conv. Deposit'),

  -- IFB Retail Deposit Growth (< 20M Threshold)
  ('2025/26', 'ifb_retail_growth_lt20m',
   'IFB Retail Deposit Growth (< 20M Threshold)',
   23496.00, 0.30, 0.25, 0.10, 0.10, 0.25, 'Birr',
   'Same allocation as Incr. Retail IFB Deposit'),

  -- Account Growth (>= Birr 1,000 / Min Birr 50)
  ('2025/26', 'account_growth_ge1000',
   'Growth in Deposit Accounts (≥ Birr 1,000 / Min Birr 50)',
   4246.00, 0.10, 0.20, 0.15, 0.15, 0.40, 'Accounts',
   'BM 10%, BCSM 20%, OM 15%, RO Pool 15%, CSO Pool 40%'),

  -- FCY Generated (percentages only; branch target entered by manager)
  ('2025/26', 'fcy_generated',
   'Foreign Currency (FCY) Generation',
   0.00, 0.80, 0.05, 0.05, 0.10, 0.00, 'Birr',
   'BM 80%, BCSM 5%, OM 5%, RO Pool 10%, CSO 0%. Branch FCY target entered separately.'),

  -- Digital Channel Recruitment
  ('2025/26', 'digital_channel_recruitment',
   'Digital Channel Recruitment (Cards, Mobile, Agent, POS, Biller)',
   0.00, 0.10, 0.25, 0.15, 0.15, 0.35, 'Count',
   'BM 10%, BCSM 25%, OM 15%, RO Pool 15%, CSO Pool 35%. Branch target entered separately.'),

  -- Digital Channel Activation / Volume / Value Growth
  ('2025/26', 'digital_channel_activation',
   'Digital Channel Activation / Volume / Value Growth',
   0.00, 0.10, 0.15, 0.25, 0.15, 0.35, 'Count',
   'BM 10%, BCSM 15%, OM 25%, RO Pool 15%, CSO Pool 35%. Branch target entered separately.')

ON CONFLICT (fiscal_year, indicator_key) DO UPDATE SET
  indicator_display = EXCLUDED.indicator_display,
  branch_target     = EXCLUDED.branch_target,
  bm_pct            = EXCLUDED.bm_pct,
  bcsm_pct          = EXCLUDED.bcsm_pct,
  om_pct            = EXCLUDED.om_pct,
  ro_pool_pct       = EXCLUDED.ro_pool_pct,
  cso_pool_pct      = EXCLUDED.cso_pool_pct,
  unit              = EXCLUDED.unit,
  notes             = EXCLUDED.notes,
  updated_at        = now();

-- ─── 4. Helper view: per-individual targets (computed at query time) ─────────
CREATE OR REPLACE VIEW public.arsi_negele_individual_targets AS
WITH headcount AS (
  SELECT
    COUNT(*) FILTER (
      WHERE (lower(position) LIKE '%customer service officer%'
          OR lower(position) LIKE '%cso%')
        AND is_active = true
    )::int AS n_cso,
    COUNT(*) FILTER (
      WHERE (lower(position) LIKE '%relationship officer%'
          OR lower(position) LIKE '%\mro\m%')
        AND is_active = true
    )::int AS n_ro
  FROM public.staff_users
  WHERE lower(branch) LIKE '%arsi negele%'
)
SELECT
  t.fiscal_year,
  t.indicator_key,
  t.indicator_display,
  t.branch_target,
  t.unit,
  -- Fixed positions
  ROUND(t.branch_target * t.bm_pct,   4) AS bm_target,
  ROUND(t.branch_target * t.bcsm_pct, 4) AS bcsm_target,
  ROUND(t.branch_target * t.om_pct,   4) AS om_target,
  -- Pool totals
  ROUND(t.branch_target * t.ro_pool_pct,  4) AS ro_pool_total,
  ROUND(t.branch_target * t.cso_pool_pct, 4) AS cso_pool_total,
  -- Per-individual (dynamic)
  h.n_ro,
  h.n_cso,
  CASE WHEN h.n_ro  > 0 THEN ROUND(t.branch_target * t.ro_pool_pct  / h.n_ro,  4) ELSE 0 END AS ro_individual_target,
  CASE WHEN h.n_cso > 0 THEN ROUND(t.branch_target * t.cso_pool_pct / h.n_cso, 4) ELSE 0 END AS cso_individual_target,
  -- Percentages
  t.bm_pct, t.bcsm_pct, t.om_pct, t.ro_pool_pct, t.cso_pool_pct
FROM public.arsi_negele_branch_targets t
CROSS JOIN headcount h
WHERE t.fiscal_year = '2025/26';

-- Grant read access to authenticated users
GRANT SELECT ON public.arsi_negele_individual_targets TO authenticated;
GRANT SELECT ON public.arsi_negele_branch_targets TO authenticated;
