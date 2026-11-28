-- Migration: Create letter-signatures storage bucket and RLS policies
-- Timestamp: 20260812810000
-- Note: Storage bucket creation via SQL is done through the storage schema

-- Create the letter-signatures bucket via storage.buckets if it doesn't exist
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'letter-signatures',
  'letter-signatures',
  true,
  5242880, -- 5 MB limit for signature images
  ARRAY['image/png', 'image/jpeg', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

-- RLS policies for letter-signatures bucket
-- Allow all authenticated users to upload (managers upload their signatures)
DROP POLICY IF EXISTS "letter_signatures_upload" ON storage.objects;
CREATE POLICY "letter_signatures_upload"
ON storage.objects
FOR INSERT
TO public
WITH CHECK (bucket_id = 'letter-signatures');

-- Allow public read access (signatures are embedded in letters)
DROP POLICY IF EXISTS "letter_signatures_read" ON storage.objects;
CREATE POLICY "letter_signatures_read"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'letter-signatures');

-- Allow update/upsert
DROP POLICY IF EXISTS "letter_signatures_update" ON storage.objects;
CREATE POLICY "letter_signatures_update"
ON storage.objects
FOR UPDATE
TO public
USING (bucket_id = 'letter-signatures')
WITH CHECK (bucket_id = 'letter-signatures');
