-- ============================================================
-- Mapping Requests Module
-- Adds mapping_requests table for employee activity submissions
-- ============================================================

CREATE TABLE IF NOT EXISTS public.mapping_requests (
    id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
    employee_id text NOT NULL,
    employee_name text NOT NULL,
    branch text NOT NULL,
    activity_type text NOT NULL,
    activity_details jsonb NOT NULL DEFAULT '{}',
    submission_date date NOT NULL,
    submission_time time NOT NULL,
    submitted_at timestamptz NOT NULL DEFAULT now(),
    status text NOT NULL DEFAULT 'pending',
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

-- Index for fast branch + date queries
CREATE INDEX IF NOT EXISTS idx_mapping_requests_branch ON public.mapping_requests(branch);
CREATE INDEX IF NOT EXISTS idx_mapping_requests_employee_id ON public.mapping_requests(employee_id);
CREATE INDEX IF NOT EXISTS idx_mapping_requests_submission_date ON public.mapping_requests(submission_date);
CREATE INDEX IF NOT EXISTS idx_mapping_requests_activity_type ON public.mapping_requests(activity_type);
CREATE INDEX IF NOT EXISTS idx_mapping_requests_status ON public.mapping_requests(status);

-- Enable RLS
ALTER TABLE public.mapping_requests ENABLE ROW LEVEL SECURITY;

-- Allow all authenticated reads (service role bypasses RLS)
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'mapping_requests' AND policyname = 'allow_all_mapping_requests'
    ) THEN
        CREATE POLICY allow_all_mapping_requests ON public.mapping_requests
            FOR ALL USING (true) WITH CHECK (true);
    END IF;
END $$;
