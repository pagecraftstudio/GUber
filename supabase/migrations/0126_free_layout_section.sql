-- 0126 (builder B1): a `free` website section (absolutely positioned text and image elements on a 12-column grid).
--
-- DESIGN
--   * website_sections.type CHECK gains 'free'. Content is {style?, layout:{rows, elements[]}}; no new table or grant. build_site_snapshot copies type/content
--     as they are; media in elements (`image_media_id`) is already validated (same company, public bucket, not SVG) and collected by the generic
--     0046 walkers, which recurse into arrays.
--   * app_private.validate_free_layout(jsonb) re-checks the SHAPE in the database (the zod schema in the app only gives field errors earlier): only the
--     keys below, bounded integers, enum values, hex colours, at most 40 elements, unique ids, every element inside the grid and the section. The shape
--     check cannot be bypassed from a client that talks to PostgREST directly. Text safety (no raw HTML, no script URLs) stays with validate_site_json.
--   * site_content_guard (0046) calls it for type 'free'. Existing rows are not re-validated; publish_website re-validates the draft.
--
-- ROLLBACK (manual)
--   delete from public.website_sections where type = 'free';
--   alter table public.website_sections drop constraint website_sections_type_check;
--   alter table public.website_sections add constraint website_sections_type_check
--     check (type in ('hero','about','features','routes','trips','faq','contact','footer','rich_text','image','subscriptions'));
--   restore site_content_guard from 0046; drop function app_private.validate_free_layout(jsonb);
-- RUNNER NOTE: requires 0046 and 0051. Apply BEFORE deploying code that can insert this type.
set search_path = public, extensions;

alter table public.website_sections drop constraint website_sections_type_check;
alter table public.website_sections add constraint website_sections_type_check
  check (type in ('hero','about','features','routes','trips','faq','contact','footer','rich_text','image','subscriptions','free'));

create or replace function app_private.validate_free_layout(p jsonb) returns void
language plpgsql immutable set search_path = '' as $$
declare e jsonb; k text; rows integer; ids text[] := '{}'; x integer; y integer; w integer; h integer; ts jsonb;
begin
  if p is null then return; end if;
  if jsonb_typeof(p) <> 'object' or exists (select 1 from jsonb_object_keys(p) key where key not in ('rows', 'elements')) then
    raise exception 'layout shape is not allowed' using errcode = '22023'; end if;
  if jsonb_typeof(p -> 'rows') <> 'number' or (p ->> 'rows') !~ '^[0-9]+$' or (p ->> 'rows')::integer not between 4 and 80 then
    raise exception 'layout rows out of range' using errcode = '22023'; end if;
  rows := (p ->> 'rows')::integer;
  if jsonb_typeof(p -> 'elements') <> 'array' or jsonb_array_length(p -> 'elements') > 40 then
    raise exception 'layout has too many elements' using errcode = '22023'; end if;

  for e in select * from jsonb_array_elements(p -> 'elements') loop
    if jsonb_typeof(e) <> 'object' then raise exception 'layout element shape' using errcode = '22023'; end if;
    for k in select jsonb_object_keys(e) loop
      if k not in ('id', 'kind', 'x', 'y', 'w', 'h', 'z', 'text', 'text_style', 'image_media_id', 'alt', 'fit') then
        raise exception 'layout element key is not allowed' using errcode = '22023', hint = k; end if;
    end loop;
    if e ->> 'kind' not in ('text', 'image') then raise exception 'layout element kind' using errcode = '22023'; end if;
    if e ->> 'kind' = 'text' and (e ? 'image_media_id' or e ? 'alt' or e ? 'fit') then raise exception 'text element has image keys' using errcode = '22023'; end if;
    if e ->> 'kind' = 'image' and (e ? 'text' or e ? 'text_style') then raise exception 'image element has text keys' using errcode = '22023'; end if;
    if coalesce(e ->> 'id', '') !~ '^[a-z0-9-]{1,24}$' or (e ->> 'id') = any (ids) then raise exception 'layout element id' using errcode = '22023'; end if;
    ids := ids || (e ->> 'id');
    foreach k in array array['x', 'y', 'w', 'h', 'z'] loop
      if jsonb_typeof(e -> k) <> 'number' or (e ->> k) !~ '^[0-9]+$' then raise exception 'layout element number' using errcode = '22023', hint = k; end if;
    end loop;
    x := (e ->> 'x')::integer; y := (e ->> 'y')::integer; w := (e ->> 'w')::integer; h := (e ->> 'h')::integer;
    if w < 1 or h < 1 or x + w > 12 or y + h > rows or (e ->> 'z')::integer > 50 then raise exception 'layout element outside the grid' using errcode = '22023'; end if;
    if e ? 'fit' and e ->> 'fit' not in ('cover', 'contain') then raise exception 'layout image fit' using errcode = '22023'; end if;
    foreach k in array array['text', 'alt'] loop
      if e ? k and (jsonb_typeof(e -> k) <> 'object' or exists (select 1 from jsonb_each(e -> k) j where j.key not in ('ar', 'en') or jsonb_typeof(j.value) <> 'string' or length(j.value #>> '{}') > case when k = 'text' then 1000 else 200 end))
      then raise exception 'layout element text' using errcode = '22023'; end if;
    end loop;
    if e ? 'text_style' then
      ts := e -> 'text_style';
      if jsonb_typeof(ts) <> 'object' or exists (select 1 from jsonb_object_keys(ts) key where key not in ('color', 'size', 'weight', 'italic', 'underline', 'align')) then
        raise exception 'layout text style' using errcode = '22023'; end if;
      if ts ? 'color' and (jsonb_typeof(ts -> 'color') <> 'string' or (ts ->> 'color') !~ '^#[0-9a-fA-F]{6}$') then raise exception 'layout text color' using errcode = '22023'; end if;
      if ts ? 'size' and (jsonb_typeof(ts -> 'size') <> 'number' or (ts ->> 'size') !~ '^[0-9]+$' or (ts ->> 'size')::integer not between 12 and 96) then raise exception 'layout text size' using errcode = '22023'; end if;
      if ts ? 'weight' and ts ->> 'weight' not in ('normal', 'medium', 'bold') then raise exception 'layout text weight' using errcode = '22023'; end if;
      if ts ? 'align' and ts ->> 'align' not in ('start', 'center', 'end') then raise exception 'layout text align' using errcode = '22023'; end if;
      foreach k in array array['italic', 'underline'] loop
        if ts ? k and jsonb_typeof(ts -> k) <> 'boolean' then raise exception 'layout text flag' using errcode = '22023'; end if;
      end loop;
    end if;
  end loop;
end $$;
revoke all on function app_private.validate_free_layout(jsonb) from public, anon, authenticated;

create or replace function app_private.site_content_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'website_sections' then
    if new.type = 'free' then perform app_private.validate_free_layout(new.content -> 'layout'); end if;
    perform app_private.validate_site_json(new.company_id, new.content);
  elsif tg_table_name = 'website_pages' then
    perform app_private.validate_site_json(new.company_id, jsonb_build_array(new.title, new.seo_title, new.seo_description));
  else
    perform app_private.validate_site_json(new.company_id, jsonb_build_array(new.site_title, new.meta_description, new.contact_address, new.footer_text));
    perform app_private.validate_site_json(new.company_id, app_private.social_as_urls(new.social_links));
    perform app_private.validate_site_json(new.company_id, to_jsonb(coalesce(new.contact_email, '') || ' ' || coalesce(new.contact_phone, '') || ' ' || coalesce(new.contact_whatsapp, '')));
  end if;
  return new;
end $$;
revoke all on function app_private.site_content_guard() from public, anon, authenticated;
