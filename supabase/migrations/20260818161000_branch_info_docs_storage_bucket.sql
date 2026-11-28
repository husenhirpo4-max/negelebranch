-- Create branch-info-docs storage bucket for Info menu documents
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'branch-info-docs',
    'branch-info-docs',
    true,
    52428800,
    ARRAY[
        'image/png',
        'image/jpeg',
        'image/jpg',
        'application/pdf',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/octet-stream'
    ]
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Storage RLS: allow all authenticated operations (app enforces branch isolation)
DROP POLICY IF EXISTS "info_docs_storage_select" ON storage.objects;
CREATE POLICY "info_docs_storage_select"
ON storage.objects FOR SELECT
USING (bucket_id = 'branch-info-docs');

DROP POLICY IF EXISTS "info_docs_storage_insert" ON storage.objects;
CREATE POLICY "info_docs_storage_insert"
ON storage.objects FOR INSERT
WITH CHECK (bucket_id = 'branch-info-docs');

DROP POLICY IF EXISTS "info_docs_storage_update" ON storage.objects;
CREATE POLICY "info_docs_storage_update"
ON storage.objects FOR UPDATE
USING (bucket_id = 'branch-info-docs')
WITH CHECK (bucket_id = 'branch-info-docs');

DROP POLICY IF EXISTS "info_docs_storage_delete" ON storage.objects;
CREATE POLICY "info_docs_storage_delete"
ON storage.objects FOR DELETE
USING (bucket_id = 'branch-info-docs');
