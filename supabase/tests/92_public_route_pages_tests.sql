-- 92: place_key, public_route_page, public_route_pages (0104). Requires 01 fixtures + 05 + 08 (A u(101) active+published, route u(201) Fayoum>Cairo with open trips; B u(102) unpublished; C u(103) suspended).
select t.as_admin();
delete from t.results where name like 's92: %';
insert into routes (id, company_id, name, origin_name, destination_name) values
  (t.u(92001), t.u(101), 'S92 arabic', 'الفَيُّوم', 'القاهرة'),
  (t.u(92002), t.u(101), 'S92 latin', ' Nasr  City! ', 'Giza-to-Zoo'),
  (t.u(92003), t.u(101), 'S92 symbols only', '!!!', 'Cairo');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(92101), t.u(101), t.u(92001), t.u(221), t.u(231), now() + interval '3 days',            now() + interval '3 days 2 hours', 33, 5, 'scheduled'),
  (t.u(92102), t.u(101), t.u(92001), t.u(221), t.u(231), now() + interval '20 days',           now() + interval '20 days 2 hours', 1, 5, 'scheduled'),
  (t.u(92104), t.u(101), t.u(92002), t.u(221), t.u(231), now() + interval '2 days',            now() + interval '2 days 2 hours', 20, 5, 'scheduled'),
  (t.u(92105), t.u(101), t.u(92003), t.u(221), t.u(231), now() + interval '2 days 3 hours',    now() + interval '2 days 5 hours', 20, 5, 'scheduled'),
  (t.u(92106), t.u(101), t.u(201),   t.u(221), t.u(231), now() + interval '2 days 6 hours',    now() + interval '2 days 8 hours', 15, 5, 'scheduled');
insert into trips (id, company_id, route_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(92103), t.u(101), t.u(92001), now() + interval '4 days', now() + interval '4 days 2 hours', 9, 5, 'draft');

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(92008), t.u(101), 'S92 english twin', 'Fayoum', 'Cairo');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
  values (t.u(92107), t.u(101), t.u(92008), t.u(221), t.u(231), now() + interval '6 days', now() + interval '6 days 2 hours', 44, 5, 'scheduled');

create or replace function t.pg92(p_slug text) returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform t.as_anon();
  begin select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) into r from public.public_route_page(p_slug, 100) x; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return jsonb_build_object('err', sqlstate); end;
end $$;
create or replace function t.pgs92() returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform t.as_anon();
  begin select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) into r from public.public_route_pages(500) x; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return jsonb_build_object('err', sqlstate); end;
end $$;
create or replace function t.key92(p text) returns text language sql security definer as $$ select app_private.place_key(p) $$;
grant execute on function t.pg92(text), t.pgs92(), t.key92(text) to anon, authenticated;

-- place_key
select t.eq('s92: key trims, lowers, collapses', t.key92(' Nasr  City! '), 'nasr-city');
select t.eq('s92: key drops Arabic marks and unifies ta marbuta', t.key92('القاهرة'), 'القاهره');
select t.eq('s92: key unifies hamza/alef and removes diacritics', t.key92('أسيوط') || '|' || t.key92('الفَيُّوم') || '|' || t.key92('الفيوم'), 'اسيوط|الفيوم|الفيوم');
select t.eq('s92: key of symbols or null is empty', t.key92('!!!') || '|' || coalesce(t.key92(null), 'null'), '|');

-- page: key match, 14-day window, status
select t.eq('s92: page for the Arabic route returns only the in-window scheduled trip', (select string_agg((e ->> 'price'), ',') from jsonb_array_elements(t.pg92('الفيوم-to-القاهره')) e), '33.00');
select t.eq('s92: page returns the stored (display) names', (select (e ->> 'origin_name') || '>' || (e ->> 'destination_name') from jsonb_array_elements(t.pg92('الفيوم-to-القاهره')) e limit 1), 'الفَيُّوم>القاهرة');
select t.eq('s92: slug is case/space insensitive', jsonb_array_length(t.pg92('  NASR-CITY-to-giza-to-zoo '))::text, '1');
select t.eq('s92: a city name containing "-to-" is not mis-split', jsonb_array_length(t.pg92('nasr-city-to-giza'))::text, '0');
select t.eq('s92: unknown, empty and null slugs give nothing', jsonb_array_length(t.pg92('nowhere-to-nothing'))::text || jsonb_array_length(t.pg92(''))::text || jsonb_array_length(t.pg92(null))::text, '000');
select t.eq('s92: symbols-only city never gets a page', jsonb_array_length(t.pg92('-to-cairo'))::text, '0');

-- place-keyed canonical slug (0108): Arabic-named and English-named routes of the same cities share one page
select t.eq('s92: canonical page has both routes', (select count(*) from jsonb_array_elements(t.pg92('fayoum-to-cairo')) e where e ->> 'price' in ('33.00', '44.00')), 2::bigint);
select t.eq('s92: every row carries the canonical slug and both languages', (select string_agg(distinct (e ->> 'route_slug') || '|' || (e ->> 'origin_ar') || '|' || (e ->> 'destination_en'), ';') from jsonb_array_elements(t.pg92('fayoum-to-cairo')) e), 'fayoum-to-cairo|الفيوم|Cairo');
select t.eq('s92: the old name-key slug still resolves and reports the canonical slug', (select string_agg(distinct e ->> 'route_slug', ',') from jsonb_array_elements(t.pg92('الفيوم-to-القاهره')) e), 'fayoum-to-cairo');
select t.eq('s92: list has one row for the two routes', (select count(*) from jsonb_array_elements(t.pgs92()) e where e ->> 'slug' = 'fayoum-to-cairo'), 1::bigint);
select t.eq('s92: free-text route keeps the name-key slug and has no place names', (select (e ->> 'route_slug') || '|' || coalesce(e ->> 'origin_ar', 'null') from jsonb_array_elements(t.pg92('nasr-city-to-giza-to-zoo')) e limit 1), 'nasr-city-to-giza-to-zoo|null');

-- oracle: pages == public_search_trips grouped by key, window 14 days
create or replace function t.orc92() returns text language sql security definer as $$
  select coalesce(string_agg(k || '|' || n, ';' order by k), '') from (
    select coalesce(po.slug || '-to-' || pd.slug, app_private.place_key(x.origin_name) || '-to-' || app_private.place_key(x.destination_name)) k, count(*) n
    from public.public_search_trips(p_limit => 100) x join public.routes r on r.id = x.route_id
      left join public.places po on po.id = r.origin_place_id left join public.places pd on pd.id = r.destination_place_id
    where x.departure_at < now() + interval '14 days'
      and app_private.place_key(x.origin_name) <> '' and app_private.place_key(x.destination_name) <> '' group by 1) z $$;
create or replace function t.cnt92() returns text language sql as $$
  select coalesce(string_agg((e ->> 'slug') || '|' || (select jsonb_array_length(t.pg92(e ->> 'slug'))), ';' order by e ->> 'slug'), '') from jsonb_array_elements(t.pgs92()) e $$;
select t.eq('s92: list of pages equals the grouped public search (same gate), and each page has the same trip count', t.cnt92(), t.orc92());

select t.eq('s92: list exposes only slug, names, company count, next departure', (select string_agg(k, ',' order by k) from (select distinct jsonb_object_keys(e) k from jsonb_array_elements(t.pgs92()) e) z), 'company_count,destination_ar,destination_en,destination_kind,destination_name,destination_slug,next_departure,origin_ar,origin_en,origin_name,slug');
select t.eq('s92: page exposes only company, cities, time, price', (select string_agg(k, ',' order by k) from (select distinct jsonb_object_keys(e) k from jsonb_array_elements(t.pg92('الفيوم-to-القاهره')) e) z), 'company_name,company_slug,currency,departure_at,destination_ar,destination_en,destination_name,origin_ar,origin_en,origin_name,price,route_slug,timezone');

-- gate: unpublish / suspend / inactive route
update website_settings set is_published = false where company_id = t.u(101);
select t.eq('s92: unpublished company has no pages', (jsonb_array_length(t.pg92('الفيوم-to-القاهره')) + jsonb_array_length(t.pgs92()))::text, '0');
update website_settings set is_published = true where company_id = t.u(101);
update routes set is_active = false where id = t.u(92001);
select t.eq('s92: inactive route disappears', jsonb_array_length(t.pg92('الفيوم-to-القاهره'))::text, '0');
update routes set is_active = true where id = t.u(92001);
select t.eq('s92: B (unpublished) and C (suspended) never appear', (select count(*) from jsonb_array_elements(t.pgs92()) e)::text > '0' and not exists (select 1 from jsonb_array_elements(t.pg92('fayoum-to-cairo')) e where e ->> 'company_slug' in (select slug::text from companies where id in (t.u(102), t.u(103)))) , 'true');

-- limits and grants
select t.eq('s92: limits are capped', ((select count(*) from public.public_route_pages(0)) <= 1 and (select count(*) from public.public_route_pages(100000)) <= 500 and (select count(*) from public.public_route_page('fayoum-to-cairo', 100000)) <= 100)::text, 'true');
select t.eq('s92: anon and authenticated may execute, place_key is private', (has_function_privilege('anon', 'public.public_route_page(text,integer)', 'execute') and has_function_privilege('anon', 'public.public_route_pages(integer)', 'execute') and not has_function_privilege('anon', 'app_private.place_key(text)', 'execute'))::text, 'true');
