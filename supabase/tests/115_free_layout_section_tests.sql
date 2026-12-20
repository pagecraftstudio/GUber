-- 115: builder B1 (0126). Free layout section: type allowed, shape bounds enforced in the database, media validated, tenant isolation.
-- Fixtures (01): A = company 101, B = 102. Media t.u(391) = A public png (created here), t.u(1151) = B public png.
select t.as_admin();
create or replace function t.err115(p_sql text) returns text language plpgsql as $$ begin execute p_sql; return 'NO ERROR'; exception when others then return sqlstate; end $$;
delete from public.website_sections where page_id = t.u(1181);
delete from public.website_pages where id = t.u(1181);
insert into public.media (id, company_id, kind, bucket, storage_path, original_filename, mime_type, size_bytes) values
  (t.u(1150), t.u(101), 'website_image', 'company-public', t.u(101)::text || '/f115.png', 'f115.png', 'image/png', 1000),
  (t.u(1151), t.u(102), 'website_image', 'company-public', t.u(102)::text || '/f115b.png', 'f115b.png', 'image/png', 1000) on conflict do nothing;
insert into public.website_pages (id, company_id, slug, title, is_home) values (t.u(1181), t.u(101), 'f115', '{"en":"F"}', false);

create or replace function t.free115(p_content text) returns text language plpgsql as $$
begin
  insert into public.website_sections (company_id, page_id, type, sort_order, content) values (t.u(101), t.u(1181), 'free', 1, p_content::jsonb);
  delete from public.website_sections where page_id = t.u(1181);
  return 'OK';
exception when others then return sqlstate;
end $$;

select t.eq('valid layout accepted', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0,"text":{"en":"Hi"},"text_style":{"color":"#aa00ff","size":24,"weight":"bold","align":"center","italic":true,"underline":false}}]}}'), 'OK');
select t.eq('no layout yet is fine (empty free section)', t.free115('{}'), 'OK');
select t.eq('own-company image accepted', t.free115(format('{"layout":{"rows":10,"elements":[{"id":"i","kind":"image","x":0,"y":0,"w":6,"h":4,"z":0,"image_media_id":"%s","fit":"contain"}]}}', t.u(1150))), 'OK');
select t.eq('another company''s image refused', t.free115(format('{"layout":{"rows":10,"elements":[{"id":"i","kind":"image","x":0,"y":0,"w":6,"h":4,"z":0,"image_media_id":"%s"}]}}', t.u(1151))), '22023');
select t.eq('outside the grid refused', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":8,"y":0,"w":6,"h":2,"z":0}]}}'), '22023');
select t.eq('outside the section refused', t.free115('{"layout":{"rows":4,"elements":[{"id":"a","kind":"text","x":0,"y":3,"w":6,"h":3,"z":0}]}}'), '22023');
select t.eq('duplicate id refused', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0},{"id":"a","kind":"text","x":6,"y":0,"w":6,"h":2,"z":0}]}}'), '22023');
select t.eq('CSS in colour refused', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0,"text_style":{"color":"red;x:y"}}]}}'), '22023');
select t.eq('font size out of range refused', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0,"text_style":{"size":300}}]}}'), '22023');
select t.eq('unknown element key refused', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0,"onclick":"x"}]}}'), '22023');
select t.eq('unknown layout key refused', t.free115('{"layout":{"rows":10,"elements":[],"css":"x"}}'), '22023');
select t.eq('rows out of range refused', t.free115('{"layout":{"rows":500,"elements":[]}}'), '22023');
select t.eq('negative / fractional numbers refused', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":-1,"y":0,"w":6,"h":2,"z":0}]}}'), '22023');
select t.eq('41 elements refused', t.free115((select jsonb_build_object('layout', jsonb_build_object('rows', 80, 'elements', jsonb_agg(jsonb_build_object('id', 'e' || g, 'kind', 'text', 'x', 0, 'y', 0, 'w', 1, 'h', 1, 'z', 0))))::text from generate_series(1, 41) g)), '22023');
select t.eq('raw HTML in element text refused by the generic guard', t.free115('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0,"text":{"en":"<script>x</script>"}}]}}'), '22023');
select t.eq('text element carrying image keys refused', t.free115(format('{"layout":{"rows":10,"elements":[{"id":"a","kind":"text","x":0,"y":0,"w":6,"h":2,"z":0,"image_media_id":"%s"}]}}', t.u(1150))), '22023');
select t.eq('other section types are unaffected by the layout check', t.err115($$insert into public.website_sections (company_id, page_id, type, sort_order, content) values (t.u(101), t.u(1181), 'about', 9, '{"layout":{"rows":999}}')$$), 'NO ERROR');
delete from public.website_sections where page_id = t.u(1181);
select t.eq('unknown section type still refused', t.err115($$insert into public.website_sections (company_id, page_id, type, sort_order, content) values (t.u(101), t.u(1181), 'freeform', 1, '{}')$$), '23514');
delete from public.website_pages where id = t.u(1181);
