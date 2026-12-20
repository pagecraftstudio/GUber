-- 0127 (builder B2a): header look. Navigation bar background, navigation text colour and logo height, kept with the other look settings.
--
-- DESIGN
--   * Three nullable columns on website_settings (null = the platform look, exactly as before): nav_bg and nav_text are validated hex colours (CHECK),
--     logo_height is an integer between 24 and 96 pixels (CHECK). Never free CSS.
--   * build_site_snapshot (0050) is replaced with the same body plus `theme.nav_bg`, `theme.nav_text`, `theme.logo_height`. Snapshots published
--     before this migration have none of them and render the standard header. The renderer ALSO checks the colour pair for readable contrast
--     (4.5:1) and ignores an unreadable pair, so a bad combination can never reach visitors.
--   * No new table, policy or grant: website_settings keeps its existing RLS and the existing write path (updateSettings).
--
-- ROLLBACK (manual)
--   restore build_site_snapshot from 0050; alter table public.website_settings drop column nav_bg, drop column nav_text, drop column logo_height;
-- RUNNER NOTE: requires 0050 and 0126. Apply BEFORE deploying code that writes these columns.
set search_path = public, extensions;

alter table public.website_settings
  add column nav_bg text, add column nav_text text, add column logo_height smallint,
  add constraint website_settings_nav_bg_chk check (nav_bg is null or nav_bg ~ '^#[0-9a-fA-F]{6}$'),
  add constraint website_settings_nav_text_chk check (nav_text is null or nav_text ~ '^#[0-9a-fA-F]{6}$'),
  add constraint website_settings_logo_height_chk check (logo_height is null or logo_height between 24 and 96);

create or replace function app_private.build_site_snapshot(p_company uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_ws public.website_settings%rowtype; v_pages jsonb; v_media jsonb; v_ids uuid[]; v_snapshot jsonb;
begin
  select * into v_ws from public.website_settings where company_id = p_company;
  if not found then raise exception 'website settings are missing' using errcode = '23514'; end if;
  if v_ws.site_title is null or v_ws.site_title = '{}'::jsonb then raise exception 'site title is required' using errcode = '23514'; end if;

  if not exists (select 1 from public.website_pages p where p.company_id = p_company and p.is_home and p.is_published) then
    raise exception 'a published home page is required' using errcode = '23514';
  end if;
  if not exists (select 1 from public.website_sections s join public.website_pages p on p.id = s.page_id and p.company_id = s.company_id
                  where s.company_id = p_company and p.is_home and p.is_published and s.is_enabled) then
    raise exception 'the home page needs at least one enabled section' using errcode = '23514';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'slug', p.slug, 'title', p.title, 'is_home', p.is_home, 'seo_title', p.seo_title, 'seo_description', p.seo_description,
           'sections', coalesce((select jsonb_agg(jsonb_build_object('type', s.type, 'content', s.content) order by s.sort_order, s.id)
                                   from public.website_sections s where s.page_id = p.id and s.company_id = p.company_id and s.is_enabled), '[]'::jsonb))
         order by p.is_home desc, p.slug), '[]'::jsonb)
    into v_pages from public.website_pages p where p.company_id = p_company and p.is_published;

  perform app_private.validate_site_json(p_company, v_pages);
  perform app_private.validate_site_json(p_company, jsonb_build_array(v_ws.site_title, v_ws.meta_description, v_ws.contact_address, v_ws.footer_text));
  perform app_private.validate_site_json(p_company, app_private.social_as_urls(v_ws.social_links));

  select array_agg(distinct id) into v_ids from (
    select app_private.collect_media_ids(v_pages) as id
    union select v_ws.logo_media_id union select v_ws.favicon_media_id) x where id is not null;

  select coalesce(jsonb_object_agg(m.id::text, jsonb_build_object(
           'path', m.storage_path, 'alt', m.alt_text, 'width', m.width, 'height', m.height, 'mime', m.mime_type)), '{}'::jsonb)
    into v_media from public.media m
   where m.id = any (coalesce(v_ids, '{}')) and m.company_id = p_company and m.deleted_at is null and m.bucket = 'company-public' and m.mime_type <> 'image/svg+xml';

  v_snapshot := jsonb_build_object(
    'schema_version', 1,
    'settings', jsonb_build_object(
      'site_title', v_ws.site_title, 'meta_description', v_ws.meta_description,
      'logo_media_id', v_ws.logo_media_id, 'favicon_media_id', v_ws.favicon_media_id,
      'primary_color', v_ws.primary_color, 'secondary_color', v_ws.secondary_color,
      'font_heading', v_ws.font_heading, 'font_body', v_ws.font_body,
      'theme', jsonb_build_object('font_heading', v_ws.font_heading, 'font_body', v_ws.font_body, 'button_style', v_ws.button_style,
        'nav_bg', v_ws.nav_bg, 'nav_text', v_ws.nav_text, 'logo_height', v_ws.logo_height),
      'contact_email', v_ws.contact_email, 'contact_phone', v_ws.contact_phone, 'contact_whatsapp', v_ws.contact_whatsapp,
      'contact_address', v_ws.contact_address, 'social_links', v_ws.social_links, 'footer_text', v_ws.footer_text),
    'pages', v_pages,
    'media', v_media);

  if pg_column_size(v_snapshot) > 1048576 then raise exception 'site is too large to publish' using errcode = '54000'; end if;
  return v_snapshot;
end $$;
revoke all on function app_private.build_site_snapshot(uuid) from public, anon, authenticated;
