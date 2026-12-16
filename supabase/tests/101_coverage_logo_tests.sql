-- 101: public_marketplace_coverage logo_path (0111). Requires 01 fixtures + 05 + 08 (A u(101) published with a bookable trip).
select t.as_admin();
delete from t.results where name like 's101: %';
insert into media (id, company_id, kind, bucket, storage_path, original_filename, mime_type, size_bytes)
  values (t.u(101001), t.u(101), 'logo', 'company-public', t.u(101)::text || '/logo.png', 'logo.png', 'image/png', 1000),
         (t.u(101002), t.u(101), 'logo', 'company-private', t.u(101)::text || '/private.png', 'private.png', 'image/png', 1000);
create function t.s101() returns text language plpgsql as $$
declare r text;
begin perform t.as_anon();
  select coalesce(string_agg(distinct coalesce(logo_path, '-'), ','), 'none') into r from public.public_marketplace_coverage(100) where company_slug = (select slug::text from public.companies where id = t.u(101));
  perform t.as_admin(); return r; end $$;
update website_settings set logo_media_id = null where company_id = t.u(101);
select t.eq('s101: no logo set gives null', t.s101(), '-');
update website_settings set logo_media_id = t.u(101001) where company_id = t.u(101);
select t.eq('s101: public raster logo returns its path', t.s101(), t.u(101)::text || '/logo.png');
update website_settings set logo_media_id = t.u(101002) where company_id = t.u(101);
select t.eq('s101: a private-bucket media is never returned', t.s101(), '-');
update website_settings set logo_media_id = t.u(101001) where company_id = t.u(101);
update media set deleted_at = now() where id = t.u(101001);
select t.eq('s101: a deleted logo is never returned', t.s101(), '-');
