-- 116: builder B2a (0127). Header look columns: CHECKs, snapshot carries them, RLS unchanged (company A cannot write B's settings).
select t.as_admin();
create or replace function t.err116(p_sql text) returns text language plpgsql as $$ begin execute p_sql; return 'NO ERROR'; exception when others then return sqlstate; end $$;
insert into public.website_settings (company_id, site_title) values (t.u(101), '{"en":"A"}') on conflict (company_id) do nothing;
select t.eq('valid header look saved', t.err116($$update public.website_settings set nav_bg = '#0f172a', nav_text = '#ffffff', logo_height = 48 where company_id = t.u(101)$$), 'NO ERROR');
select t.eq('non-hex bar colour refused', t.err116($$update public.website_settings set nav_bg = 'red;x:y' where company_id = t.u(101)$$), '23514');
select t.eq('non-hex text colour refused', t.err116($$update public.website_settings set nav_text = '#fff' where company_id = t.u(101)$$), '23514');
select t.eq('logo height below range refused', t.err116($$update public.website_settings set logo_height = 10 where company_id = t.u(101)$$), '23514');
select t.eq('logo height above range refused', t.err116($$update public.website_settings set logo_height = 200 where company_id = t.u(101)$$), '23514');
select t.eq('null means the platform look', t.err116($$update public.website_settings set nav_bg = null, nav_text = null, logo_height = null where company_id = t.u(101)$$), 'NO ERROR');
update public.website_settings set nav_bg = '#0f172a', nav_text = '#ffffff', logo_height = 64, site_title = '{"en":"A"}' where company_id = t.u(101);
delete from public.website_sections where company_id = t.u(101); delete from public.website_pages where company_id = t.u(101);
insert into public.website_pages (id, company_id, slug, title, is_home, is_published) values (t.u(1161), t.u(101), '', '{"en":"Home"}', true, true);
insert into public.website_sections (company_id, page_id, type, sort_order, content) values (t.u(101), t.u(1161), 'about', 1, '{"body":{"en":"x"}}');
select t.eq('the snapshot carries the header look in settings.theme',
  (select (app_private.build_site_snapshot(t.u(101)) -> 'settings' -> 'theme' ->> 'nav_bg') || '/' || (app_private.build_site_snapshot(t.u(101)) -> 'settings' -> 'theme' ->> 'logo_height')), '#0f172a/64');
select t.as_user(t.u(7));
update public.website_settings set nav_bg = '#000000' where company_id = t.u(101);   -- RLS hides the row: zero rows, no error
select t.as_admin();
select t.eq('company B owner could not change A''s header look', (select nav_bg from public.website_settings where company_id = t.u(101)), '#0f172a');
delete from public.website_sections where company_id = t.u(101); delete from public.website_pages where company_id = t.u(101);
