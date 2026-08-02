-- Migration: Add cash_collection_account_numbers column to activity_logs
-- This stores an array of 14-15 digit account numbers submitted with Cash Collection reports

ALTER TABLE public.activity_logs
  ADD COLUMN IF NOT EXISTS cash_collection_account_numbers TEXT[] DEFAULT NULL;
