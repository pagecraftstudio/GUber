-- 99: universities as places (0109). Requires 01 fixtures + 05 + 08 (A u(101) active+published, bus u(221), driver u(231)).
select t.as_admin();
delete from t.results where name like 's99: %';
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(99901), t.u(101), 'S99 gate', 'الفيوم', 'جامعة الجلالة بوابة ١');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(99002), t.u(101), 'S99 english', 'Fayoum', 'Galala University');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
  values (t.u(99101), t.u(101), t.u(99002), t.u(221), t.u(231), now() + interval '10 days', now() + interval '10 days 2 hours', 40, 5, 'scheduled');
create function t.s99_uni() returns uuid language sql as $$ select id from public.places where kind = 'university' and slug = 'galala-university' $$;
create function t.s99_sug(p_q text) returns text language plpgsql as $$
declare r text;
begin perform t.as_anon(); select coalesce(string_agg(slug || ':' || kind, ',' order by slug), '') into r from public.public_place_suggest(p_q, 8); perform t.as_admin(); return r; end $$;
create function t.s99_pages() returns table (slug text, destination_slug text, destination_kind text, company_count integer) language plpgsql as $$
begin perform t.as_anon(); return query select p.slug, p.destination_slug, p.destination_kind, p.company_count from public.public_route_pages(500) p where p.slug = 'fayoum-to-galala-university'; end $$;

select t.eq('s99: galala university exists once, under the Galala city', (select count(*) from public.places u join public.places c on c.id = u.parent_id and c.kind = 'city' and c.slug = 'new-galala' where u.kind = 'university' and u.slug = 'galala-university'), 1::bigint);
select t.eq('s99: english name resolves to the university', app_private.resolve_place('Galala University'), t.s99_uni());
select t.eq('s99: arabic name resolves to the university', app_private.resolve_place('جامعة الجلالة'), t.s99_uni());
select t.eq('s99: gate alias resolves to the university', app_private.resolve_place('بوابة جامعة الجلالة رقم ١'), t.s99_uni());
select t.eq('s99: the bare city name still resolves to the city, not the university', (select kind from public.places where id = app_private.resolve_place('الجلالة')), 'city');
select t.eq('s99: ordinary city resolution is unchanged', (select slug from public.places where id = app_private.resolve_place('Cairo')), 'cairo');
select t.eq('s99: route with the gate name gets the university id', (select destination_place_id from routes where id = t.u(99901)), t.s99_uni());
select t.eq('s99: route with the english name gets the university id', (select destination_place_id from routes where id = t.u(99002)), t.s99_uni());
select t.eq('s99: suggestions list the university with kind', position('galala-university:university' in t.s99_sug('galala univ')) > 0, true);
select t.eq('s99: arabic suggestion finds it too', position('galala-university:university' in t.s99_sug('جامعة الجلالة')) > 0, true);
select t.eq('s99: route page list carries the university slug and kind', (select destination_slug || ':' || destination_kind from t.s99_pages()), 'galala-university:university');
select t.eq('s99: the route page slug is place-keyed', (select slug from t.s99_pages()), 'fayoum-to-galala-university');
select t.as_anon();
select t.eq('s99: anon can read the university row', (select count(*) from public.places where kind = 'university' and slug = 'galala-university'), 1::bigint);
select t.raises('s99: anon cannot write places', $$update public.places set name_en = 'x' where kind = 'university'$$, '42501');
select t.as_admin();
