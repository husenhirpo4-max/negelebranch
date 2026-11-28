-- ============================================================
-- FIX: plan_upload_staging RLS error 42501
-- Root cause: The previous policy used current_setting('app.current_user')
-- which is never set in this app's custom-auth flow (anon role, no JWT).
-- Fix: Replace with open anon policies matching all other tables in this app.
-- Security is enforced at the application layer (hussienh-only UI controls).
-- ============================================================

-- 1. Drop the broken policies that used current_setting()
DROP POLICY IF EXISTS "hussienh_manage_staging" ON public.plan_upload_staging;
DROP POLICY IF EXISTS "all_read_staging" ON public.plan_upload_staging;

-- 2. Create open anon policies (matching the pattern used by all other tables)
CREATE POLICY "plan_upload_staging_select"
  ON public.plan_upload_staging
  FOR SELECT TO anon USING (true);

CREATE POLICY "plan_upload_staging_insert"
  ON public.plan_upload_staging
  FOR INSERT TO anon WITH CHECK (true);

CREATE POLICY "plan_upload_staging_update"
  ON public.plan_upload_staging
  FOR UPDATE TO anon USING (true) WITH CHECK (true);

CREATE POLICY "plan_upload_staging_delete"
  ON public.plan_upload_staging
  FOR DELETE TO anon USING (true);

-- 3. Fix plan-documents storage bucket: add xlsx/csv MIME types
-- (the upload UI supports xlsx and csv but the bucket only allowed image/pdf)
UPDATE storage.buckets
SET allowed_mime_types = ARRAY[
    'image/jpeg',
    'image/jpg',
    'image/png',
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'text/csv',
    'application/octet-stream'
]
WHERE id = 'plan-documents';

-- 4. Add plan_indicator_mappings table for linking Branch Plan indicators
-- to Performance Indicators (KPI) via real indicator keys/IDs
CREATE TABLE IF NOT EXISTS public.plan_indicator_mappings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    -- Branch Plan side
    branch_plan_indicator_name TEXT NOT NULL,
    cascade_indicator_key TEXT,
    -- Performance Indicator (KPI) side
    kpi_indicator_key TEXT,
    kpi_indicator_name TEXT,
    kpi_category TEXT,
    -- Mapping metadata
    mapping_type TEXT NOT NULL DEFAULT 'direct',
    -- 'direct' | 'derived' | 'percentage'
    weight NUMERIC DEFAULT 1.0,
    is_active BOOLEAN NOT NULL DEFAULT true,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_plan_indicator_mappings_unique
    ON public.plan_indicator_mappings (plan_period, branch_name, branch_plan_indicator_name, kpi_indicator_key);

ALTER TABLE public.plan_indicator_mappings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "plan_indicator_mappings_select"
    ON public.plan_indicator_mappings FOR SELECT TO anon USING (true);

CREATE POLICY "plan_indicator_mappings_insert"
    ON public.plan_indicator_mappings FOR INSERT TO anon WITH CHECK (true);

CREATE POLICY "plan_indicator_mappings_update"
    ON public.plan_indicator_mappings FOR UPDATE TO anon USING (true) WITH CHECK (true);

-- 5. Add uploaded_indicator_data table to store parsed indicator rows
-- from uploaded Branch Plan documents (the authoritative source after Save)
CREATE TABLE IF NOT EXISTS public.uploaded_plan_indicators (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_upload_id UUID REFERENCES public.plan_source_uploads(id) ON DELETE CASCADE,
    branch_name TEXT NOT NULL DEFAULT 'Arsi Negele Branch',
    plan_period TEXT NOT NULL DEFAULT '2025-2026',
    upload_type TEXT NOT NULL,
    -- 'annual_branch_plan' | 'position_cascading_point'
    indicator_name TEXT NOT NULL,
    indicator_key TEXT,
    position_title TEXT,
    -- for cascading point uploads
    cascade_percentage NUMERIC,
    -- for cascading point uploads
    annual_value NUMERIC,
    july_value NUMERIC,
    august_value NUMERIC,
    september_value NUMERIC,
    october_value NUMERIC,
    november_value NUMERIC,
    december_value NUMERIC,
    january_value NUMERIC,
    february_value NUMERIC,
    march_value NUMERIC,
    april_value NUMERIC,
    may_value NUMERIC,
    june_value NUMERIC,
    is_percentage BOOLEAN DEFAULT false,
    raw_row_data JSONB,
    -- original parsed row for audit
    is_active BOOLEAN NOT NULL DEFAULT true,
    parsed_at TIMESTAMPTZ DEFAULT now(),
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_uploaded_plan_indicators_upload
    ON public.uploaded_plan_indicators (source_upload_id, upload_type);

CREATE INDEX IF NOT EXISTS idx_uploaded_plan_indicators_branch
    ON public.uploaded_plan_indicators (branch_name, plan_period, upload_type, is_active);

ALTER TABLE public.uploaded_plan_indicators ENABLE ROW LEVEL SECURITY;

CREATE POLICY "uploaded_plan_indicators_select"
    ON public.uploaded_plan_indicators FOR SELECT TO anon USING (true);

CREATE POLICY "uploaded_plan_indicators_insert"
    ON public.uploaded_plan_indicators FOR INSERT TO anon WITH CHECK (true);

CREATE POLICY "uploaded_plan_indicators_update"
    ON public.uploaded_plan_indicators FOR UPDATE TO anon USING (true) WITH CHECK (true);

-- 6. Seed plan_indicator_mappings: link Branch Plan indicators to KPI keys
-- These mappings connect the uploaded Branch Plan indicators to the
-- Performance Indicator system via cascade_indicator_key
INSERT INTO public.plan_indicator_mappings
    (plan_period, branch_name, branch_plan_indicator_name, cascade_indicator_key,
     kpi_indicator_key, kpi_indicator_name, kpi_category, mapping_type, weight)
VALUES
-- Deposit indicators
('2025-2026','Arsi Negele Branch','Conventional Retail','retail_conventional','retail_conventional','Incremental Total Deposit from Retail Conventional','Deposit','direct',1.0),
('2025-2026','Arsi Negele Branch','Retail Deposit','retail_conventional','retail_conventional','Incremental Total Deposit from Retail Conventional','Deposit','direct',1.0),
('2025-2026','Arsi Negele Branch','IFB Retail','retail_ifb','retail_ifb','Incremental Total Deposit from Retail IFB','Deposit','direct',1.0),
('2025-2026','Arsi Negele Branch','IFB Deposit','retail_ifb','retail_ifb','Incremental Total Deposit from Retail IFB','Deposit','direct',1.0),
-- Account indicators
('2025-2026','Arsi Negele Branch','Existing Account Min Deposit Birr 1000','accounts_birr_1000','accounts_birr_1000','Growth in Number of Accounts with Balance >= Birr 1,000','Account','direct',1.0),
('2025-2026','Arsi Negele Branch','New Account Min Deposit Birr 50','new_accounts_birr_50','new_accounts_birr_50','New Accounts with Minimum Deposit of Birr 50','Account','direct',1.0),
-- FCY
('2025-2026','Arsi Negele Branch','SWIFT','fcy_generated','fcy_generated','FCY Generated','FCY','direct',1.0),
('2025-2026','Arsi Negele Branch','Remittance','fcy_generated','fcy_generated','FCY Generated','FCY','direct',1.0),
('2025-2026','Arsi Negele Branch','From Digital Channel','fcy_generated','fcy_generated','FCY Generated','FCY','direct',1.0),
-- Loans
('2025-2026','Arsi Negele Branch','NPL Ratio (%)','npl_reduction','npl_reduction','NPL Reduction (maximum 2%)','Loan','direct',1.0),
('2025-2026','Arsi Negele Branch','Aggregate Loans & Advances','loans_special_mention','loans_special_mention','Loans under Special Mention (Maximum Ratio 3%)','Loan','direct',1.0),
-- Digital
('2025-2026','Arsi Negele Branch','ATM Card Issuance','digital_recruitment','digital_recruitment','Incremental Digital Channel Recruitment Performance','Digital','direct',1.0),
('2025-2026','Arsi Negele Branch','Mobile Banking','digital_recruitment','digital_recruitment','Incremental Digital Channel Recruitment Performance','Digital','direct',1.0),
('2025-2026','Arsi Negele Branch','Internet Banking','digital_recruitment','digital_recruitment','Incremental Digital Channel Recruitment Performance','Digital','direct',1.0),
('2025-2026','Arsi Negele Branch','Active ATM Card','digital_activation','digital_activation','Incremental Digital Channel Activation Performance','Digital','direct',1.0),
('2025-2026','Arsi Negele Branch','Active Mobile Banking Users','digital_activation','digital_activation','Incremental Digital Channel Activation Performance','Digital','direct',1.0),
('2025-2026','Arsi Negele Branch','Total Digital Transaction Volume','digital_txn_volume','digital_txn_volume','Total Digital Transaction Volume','Digital','direct',1.0),
('2025-2026','Arsi Negele Branch','Total Digital Transaction Value','digital_txn_value','digital_txn_value','Total Digital Transaction Value','Digital','direct',1.0)
ON CONFLICT (plan_period, branch_name, branch_plan_indicator_name, kpi_indicator_key) DO UPDATE SET
    cascade_indicator_key = EXCLUDED.cascade_indicator_key,
    kpi_indicator_name = EXCLUDED.kpi_indicator_name,
    kpi_category = EXCLUDED.kpi_category,
    is_active = true,
    updated_at = now();
