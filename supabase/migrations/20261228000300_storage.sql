-- Phone Master Pro - 0003 storage policies
-- Private bucket for technician-owned repair attachments (photos/documents).
-- Files are stored under "<auth.uid()>/<repair-job-id>/<filename>" so each technician can only access their own folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'repair-attachments',
  'repair-attachments',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
on conflict (id) do nothing;

create policy "repair_attachments_select_own"
  on storage.objects for select to authenticated
  using (bucket_id = 'repair-attachments' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "repair_attachments_insert_own"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'repair-attachments' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "repair_attachments_update_own"
  on storage.objects for update to authenticated
  using (bucket_id = 'repair-attachments' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'repair-attachments' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "repair_attachments_delete_own"
  on storage.objects for delete to authenticated
  using (bucket_id = 'repair-attachments' and (storage.foldername(name))[1] = auth.uid()::text);
