-- ============================================================
-- Report Details Enhancement Migration
-- Add activity detail columns to activity_logs
-- ============================================================

-- Add detail columns for each activity type that requires detail tracking
ALTER TABLE public.activity_logs
    ADD COLUMN IF NOT EXISTS customer_base_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS a_birr_recruitment_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS a_birr_activation_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS card_recruitment_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS card_activation_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS biller_recruitment_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS biller_activation_details JSONB DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS agent_activation_details JSONB DEFAULT '[]'::jsonb;

-- Index for faster queries on detail columns
CREATE INDEX IF NOT EXISTS idx_activity_logs_username_date
ON public.activity_logs(username, date DESC);
