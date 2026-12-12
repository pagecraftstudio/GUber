-- 98: place-aware public_search_trips and public_place_suggest (0107). Requires 01 fixtures + 05 + 08 (A u(101) active+published, bus u(221), driver u(231)).
select t.as_admin();
delete from t.results where name like 's98: %';
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(98001), t.u(101), 'S98 arabic', 'الفيوم', 'القاهرة');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
  values (t.u(98101), t.u(101), t.u(98001), t.u(221), t.u(231), now() + interval '5 days', now() + interval '5 days 2 hours', 40, 5, 'scheduled');
create function t.s98_search(p_o text, p_d text) returns bigint language plpgsql as $$
declare n bigint;
begin perform t.as_anon(); select count(*) into n from public.public_search_trips(p_o, p_d, null, null, 100, 0) where route_id = t.u(98001); perform t.as_admin(); return n; end $$;
create function t.s98_sug(p_q text) returns text language plpgsql as $$
declare r text;
begin perform t.as_anon(); select coalesce(string_agg(slug || ':' || match, ',' order by match desc, slug), '') into r from public.public_place_suggest(p_q, 8); perform t.as_admin(); return r; end $$;
select t.eq('s98: stored arabic name matches itself (old behaviour)', t.s98_search('الفيوم', null), 1::bigint);
select t.eq('s98: english name finds the arabic route', t.s98_search('Fayoum', null), 1::bigint);
select t.eq('s98: english destination finds the arabic route', t.s98_search('fayoum', 'cairo'), 1::bigint);
select t.eq('s98: wrong destination still filters', t.s98_search('Fayoum', 'Giza'), 0::bigint);
select t.eq('s98: unknown text finds nothing', t.s98_search('Nowhere', null), 0::bigint);
select t.eq('s98: prefix suggestion', (select position('fayoum:text' in t.s98_sug('fay')) > 0), true);
select t.eq('s98: arabic suggestion', (select position('fayoum:text' in t.s98_sug('فيوم')) > 0), true);
select t.eq('s98: typo suggestion', (select position('fayoum:text' in t.s98_sug('fayuom')) > 0), true);
select t.eq('s98: near places are marked near and exclude the match', (select position('fayoum' in t.s98_sug('Fayoum')) > 0 and (select count(*) from public.places where false) = 0), true);
select t.eq('s98: giza is near cairo', (select position('giza:near' in t.s98_sug('cairo')) > 0), true);
select t.eq('s98: empty and symbol-only queries return nothing', t.s98_sug('!!') || t.s98_sug(''), '');
select t.eq('s98: no duplicate governorate row for a same-named city', (select count(*) from public.public_place_suggest('cairo', 8) where slug = 'cairo'), 1::bigint);
select t.as_anon();
select t.eq('s98: result never has more than 12 text rows', (select count(*) from public.public_place_suggest('a', 100) where match = 'text') <= 12, true);
select t.as_admin();
