-- Activity image system.
-- Reuses public.activities.image_path (no new column, no data touched).
-- Convention: image_path = 'activity-images/<file>' is read from the
-- activity-images bucket; any other value keeps resolving against the
-- legacy 'illustrations' bucket, so existing rows keep working.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('activity-images', 'activity-images', true, 1048576, array['image/jpeg','image/webp','image/png'])
on conflict (id) do update set public = excluded.public,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists cz_activity_images_select on storage.objects;
drop policy if exists cz_activity_images_admin on storage.objects;
create policy cz_activity_images_select on storage.objects for select to authenticated, anon
  using (bucket_id = 'activity-images');
create policy cz_activity_images_admin on storage.objects for all to authenticated
  using (bucket_id = 'activity-images' and public.is_admin())
  with check (bucket_id = 'activity-images' and public.is_admin());

-- Only well-formed paths may be stored (prevents broken/unsafe references).
alter table public.activities drop constraint if exists activities_image_path_chk;
alter table public.activities add constraint activities_image_path_chk
  check (image_path is null or image_path ~ '^[A-Za-z0-9._/-]{1,200}$') not valid;
