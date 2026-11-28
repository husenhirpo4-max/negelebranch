-- Allow CSV reports as Deposit Performance reference documents.
-- Only the accepted file-type list and the private bucket MIME list change.

CREATE OR REPLACE FUNCTION public.dep_register_reference(
    p_username TEXT,
    p_password TEXT,
    p_filename TEXT,
    p_file_type TEXT,
    p_file_size BIGINT,
    p_file_hash TEXT,
    p_storage_path TEXT,
    p_performance_date DATE,
    p_financial_year TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $func$
DECLARE
    c RECORD;
    existing public.deposit_reports%ROWTYPE;
    new_id UUID;
    fy TEXT;
BEGIN
    SELECT * INTO c FROM public.dep_verify_caller(p_username, p_password);
    IF NOT public.dep_can_manage_branch(c.role, c.branch, c.branch) THEN
        RAISE EXCEPTION 'FORBIDDEN';
    END IF;
    IF p_file_size IS NULL OR p_file_size <= 0 OR p_file_size > 31457280 THEN
        RAISE EXCEPTION 'FILE_TOO_LARGE';
    END IF;
    IF lower(COALESCE(p_file_type, '')) NOT IN ('xlsx', 'xls', 'csv', 'pdf', 'png', 'jpg', 'jpeg') THEN
        RAISE EXCEPTION 'UNSUPPORTED_TYPE';
    END IF;

    fy := NULLIF(btrim(COALESCE(p_financial_year, '')), '');

    IF p_file_hash IS NOT NULL THEN
        SELECT * INTO existing FROM public.deposit_reports
        WHERE branch = c.branch AND file_hash = p_file_hash
          AND reference_status IN ('draft', 'active')
        LIMIT 1;
        IF FOUND THEN
            RETURN jsonb_build_object(
                'report_id', existing.id,
                'duplicate', true,
                'reference_status', existing.reference_status,
                'storage_path', existing.storage_path
            );
        END IF;
    END IF;

    INSERT INTO public.deposit_reports (
        branch, performance_date, financial_year, reference_scope,
        original_filename, storage_path, file_type, file_size_bytes, file_hash,
        uploaded_by, extraction_status, publication_status, reference_status,
        structured_status
    ) VALUES (
        c.branch, p_performance_date, fy, COALESCE(fy, 'default'),
        p_filename, p_storage_path, lower(p_file_type), p_file_size, p_file_hash,
        c.username, 'not_required', 'pending_review', 'draft', 'not_available'
    ) RETURNING id INTO new_id;

    INSERT INTO public.deposit_report_audit (report_id, action, actor, detail)
    VALUES (new_id, 'uploaded', c.username, p_filename);

    RETURN jsonb_build_object(
        'report_id', new_id,
        'duplicate', false,
        'reference_status', 'draft',
        'storage_path', p_storage_path
    );
END;
$func$;

UPDATE storage.buckets
SET allowed_mime_types = ARRAY[
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-excel',
        'text/csv',
        'text/plain',
        'application/pdf',
        'image/png',
        'image/jpeg',
        'application/octet-stream'
    ]
WHERE id = 'deposit-reports';
