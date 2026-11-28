-- ============================================================
-- Info Documents: Add DOC/DOCX/video MIME types to bucket
-- Add document_shares table for multi-employee sharing
-- Fix bucket allowed_mime_types to include all required types
-- ============================================================

-- 1. Update bucket to allow DOC/DOCX and common video types (1KB–25MB)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'branch-info-docs',
    'branch-info-docs',
    true,
    26214400,
    ARRAY[
        'image/png',
        'image/jpeg',
        'image/jpg',
        'application/pdf',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'video/mp4',
        'video/mpeg',
        'video/quicktime',
        'video/x-msvideo',
        'video/webm',
        'video/3gpp',
        'application/octet-stream'
    ]
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 2. Add shared_with_usernames column to branch_info_documents for multi-employee sharing
ALTER TABLE public.branch_info_documents
    ADD COLUMN IF NOT EXISTS shared_with_usernames TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS shared_with_names TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS shared_with_staff_ids TEXT[] DEFAULT '{}',
    ADD COLUMN IF NOT EXISTS sharing_status TEXT NOT NULL DEFAULT 'unshared',
    ADD COLUMN IF NOT EXISTS file_size_label TEXT DEFAULT '';

-- 3. Index for sharing queries
CREATE INDEX IF NOT EXISTS idx_branch_info_docs_sharing ON public.branch_info_documents USING GIN(shared_with_usernames);
CREATE INDEX IF NOT EXISTS idx_branch_info_docs_created_at ON public.branch_info_documents(created_at);
CREATE INDEX IF NOT EXISTS idx_branch_info_docs_sharing_status ON public.branch_info_documents(sharing_status);

-- 4. Ensure storage RLS policies exist (idempotent)
DROP POLICY IF EXISTS "info_docs_storage_select_v2" ON storage.objects;
CREATE POLICY "info_docs_storage_select_v2"
ON storage.objects FOR SELECT
USING (bucket_id = 'branch-info-docs');

DROP POLICY IF EXISTS "info_docs_storage_insert_v2" ON storage.objects;
CREATE POLICY "info_docs_storage_insert_v2"
ON storage.objects FOR INSERT
WITH CHECK (bucket_id = 'branch-info-docs');

DROP POLICY IF EXISTS "info_docs_storage_update_v2" ON storage.objects;
CREATE POLICY "info_docs_storage_update_v2"
ON storage.objects FOR UPDATE
USING (bucket_id = 'branch-info-docs')
WITH CHECK (bucket_id = 'branch-info-docs');

DROP POLICY IF EXISTS "info_docs_storage_delete_v2" ON storage.objects;
CREATE POLICY "info_docs_storage_delete_v2"
ON storage.objects FOR DELETE
USING (bucket_id = 'branch-info-docs');
