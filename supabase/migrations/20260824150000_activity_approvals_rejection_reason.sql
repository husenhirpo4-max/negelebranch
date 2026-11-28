-- Migration: Add rejection_reason column to activity_approvals
-- Ensures rejection reason is stored separately from custom_remark

ALTER TABLE public.activity_approvals
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;
