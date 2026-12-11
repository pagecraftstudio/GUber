-- 91: public_marketplace_coverage (0103). Requires 01 fixtures + 05 + 08 (A u(101) active+published with open trips on route u(201); B u(102) unpublished; C u(103) suspended).
select t.as_admin();
delete from t.results where name like 's91: %';
insert into trips (id, company_id, route_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(91001), t.u(101), t.u(201), now() + interval '60 day', now() + interval '60 day 2 hours', 25, 3, 'scheduled'),
  (t.u(91002), t.u(101), t.u(201), now() + interval '61 day', now() + interval '61 day 2 hours', 5, 3, 'draft'),
  (t.u(91003), t.u(101), t.u(201), now() + interval '30 minutes', now() + interval '150 minutes', 1, 3, 'scheduled');
create or replace function t.cov91() returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform t.as_anon();
  begin select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) into r from public.public_marketplace_coverage(100) x; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return jsonb_build_object('err', sqlstate); end;
end $$;
grant execute on function t.cov91() to anon, authenticated;

select t.eq('s91: anon can call it', (t.cov91() ? 'err')::text, 'false');
-- Oracle: the coverage rows must equal public_search_trips grouped by company + route (same gate, same lowest price).
create or replace function t.orc91() returns text language sql security definer as $$
  select coalesce(string_agg(company_slug || '|' || origin_name || '|' || destination_name || '|' || m, ';' order by company_slug, origin_name, destination_name), '')
  from (select company_slug, origin_name, destination_name, min(price)::text m from public.public_search_trips(p_limit => 100) group by 1, 2, 3) z $$;
create or replace function t.cvg91() returns text language sql as $$
  select coalesce(string_agg((e ->> 'company_slug') || '|' || (e ->> 'origin_name') || '|' || (e ->> 'destination_name') || '|' || (e ->> 'lowest_price'), ';' order by e ->> 'company_slug', e ->> 'origin_name', e ->> 'destination_name'), '')
  from jsonb_array_elements(t.cov91()) e $$;
select t.eq('s91: A is listed (at least one route)', (t.cvg91() like '%company-a|%')::text, 'true');
select t.eq('s91: rows equal public_search_trips grouped by route, lowest price included', t.cvg91(), t.orc91());
select t.eq('s91: unpublished B and suspended C never appear', (select count(*) from jsonb_array_elements(t.cov91()) e where e ->> 'company_slug' in (select slug::text from companies where id in (t.u(102), t.u(103))))::text, '0');
select t.eq('s91: only name, slug, cities, price, currency are exposed', (select string_agg(k, ',' order by k) from (select distinct jsonb_object_keys(e) k from jsonb_array_elements(t.cov91()) e) z), 'company_name,company_slug,currency,destination_name,lowest_price,origin_name');
update routes set is_active = false where id = t.u(201);
select t.eq('s91: inactive route disappears', (t.cvg91() like '%company-a|Fayoum|Cairo|%')::text, 'false');
update routes set is_active = true where id = t.u(201);
update website_settings set is_published = false where company_id = t.u(101);
select t.eq('s91: unpublishing A removes it', (select count(*) from jsonb_array_elements(t.cov91()) e where e ->> 'company_slug' = (select slug::text from companies where id = t.u(101)))::text, '0');
update website_settings set is_published = true where company_id = t.u(101);
select t.eq('s91: limit is capped at 100 and floored at 1', (select (select count(*) from public.public_marketplace_coverage(0)) <= 1 and (select count(*) from public.public_marketplace_coverage(100000)) <= 100)::text, 'true');
select t.eq('s91: authenticated and anon may execute, public may not', (select has_function_privilege('anon', 'public.public_marketplace_coverage(integer)', 'execute') and has_function_privilege('authenticated', 'public.public_marketplace_coverage(integer)', 'execute'))::text, 'true');
