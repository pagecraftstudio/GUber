-- 90: public_shuttle_services (0096): "Fast trips" cards. Fixtures 990xx. Company A = t.u(101), company B = t.u(102).
-- Bus plate S90-1 and driver name 'S90 secret driver' must NEVER appear in the output.
select t.as_admin();
delete from t.results where name like 's90: %';
create temp table s90_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_buses') as bmax,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_drivers') as dmax,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_routes') as rmax;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 400 where key in ('max_shuttle_vehicles', 'max_buses', 'max_drivers', 'max_routes') and plan_id = (select id from plans where code = 'professional');
create temp table s90_web as select (select is_published from website_settings where company_id = t.u(101)) as pub, exists (select 1 from website_settings where company_id = t.u(101)) as had;
insert into website_settings (company_id, is_published) values (t.u(101), true) on conflict (company_id) do update set is_published = true;

create or replace function t.fx90(who uuid, p_sql text) returns text language plpgsql as $$
declare r text;
begin
  delete from app_private.rate_limit_counters;
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute p_sql into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate; end;
end $$;
create or replace function t.sv90() returns text language sql as $$
  select t.fx90(null, $q$select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb)::text from public.public_shuttle_services(null, 100) x where x.service_id = t.u(99021)$q$) $$;
create or replace function t.ses90() returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(99041) order by created_at desc limit 1 $$;
create or replace function t.x90(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text;
begin
  delete from app_private.rate_limit_counters;
  perform t.as_user(who);
  begin execute 'select public.' || fn || '(' || (select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)) || ')' into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
grant execute on function t.fx90(uuid, text), t.sv90(), t.ses90(), t.x90(uuid, text, text[]) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(99001), t.u(101), 'S90 route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(99011), t.u(101), t.u(99001), 'Campus gate', 1, 'both'), (t.u(99012), t.u(101), t.u(99001), 'Suez square', 2, 'both'), (t.u(99013), t.u(101), t.u(99001), 'Porto', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(99021), t.u(101), t.u(99001), 'S90 Shuttle', 'forward', true, t.u(99011), true);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(99041), t.u(101), 'S90-1', 6, 'active');
insert into drivers (id, company_id, full_name, phone, status) values (t.u(99051), t.u(101), 'S90 secret driver', '+201000096051', 'active');

select t.eq('s90: listed, no fare yet, no buses, not running', (select (j -> 0 ->> 'service_name') || '|' || coalesce(j -> 0 ->> 'lowest_fare', 'null') || '|' || (j -> 0 ->> 'running') || '|' || jsonb_array_length(j -> 0 -> 'buses')
  from (select t.sv90()::jsonb j) z), 'S90 Shuttle|null|false|0');
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values
  (t.u(101), t.u(99021), t.u(99011), t.u(99012), 12), (t.u(101), t.u(99021), t.u(99012), t.u(99013), 8), (t.u(101), t.u(99021), t.u(99011), t.u(99013), 20);
select t.eq('s90: lowest fare is the cheapest pair', (select j -> 0 ->> 'lowest_fare' from (select t.sv90()::jsonb j) z), '8.00');
select t.eq('s90: route and company name are returned', (select (j -> 0 ->> 'origin_name') || '>' || (j -> 0 ->> 'destination_name') from (select t.sv90()::jsonb j) z), 'Campus>Port');
select t.eq('s90: anon can call it (the marketplace is public)', (t.sv90() like '[{%')::text, 'true');

select t.eq('s90: the day starts with one bus', t.x90(t.u(3), 'shuttle_start_day', t.u(99021)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(99041), 'driver_id', t.u(99051), 'start_station_idx', 0, 'direction', 'forward'))::text, 's90-start') not like 'ERR%', true);
select t.eq('s90: ready bus: listed at the first station, NOT running', (select (j -> 0 ->> 'running') || '|' || (j -> 0 #>> '{buses,0,state}') || '|' || (j -> 0 #>> '{buses,0,station}') from (select t.sv90()::jsonb j) z), 'false|ready|Campus gate');
select t.eq('s90: loading makes it running', t.x90(t.u(3), 'shuttle_open_loading', t.ses90()::text, 'ready', 's90-ol') like '%loading%', true);
select t.eq('s90: running, state loading, at the first station', (select (j -> 0 ->> 'running') || '|' || (j -> 0 #>> '{buses,0,state}') || '|' || (j -> 0 #>> '{buses,0,station}') from (select t.sv90()::jsonb j) z), 'true|loading|Campus gate');
select t.eq('s90: departed: in transit between two stations', t.x90(t.u(3), 'shuttle_depart', t.ses90()::text, 'loading', 's90-dep') like '%in_transit%', true);
select t.eq('s90: moving from the first to the second station', (select (j -> 0 #>> '{buses,0,state}') || '|' || (j -> 0 #>> '{buses,0,station}') || '>' || (j -> 0 #>> '{buses,0,next_station}') from (select t.sv90()::jsonb j) z), 'in_transit|Campus gate>Suez square');
select t.eq('s90: arrived: at the second station, no next', t.x90(t.u(3), 'shuttle_arrive', t.ses90()::text, 'in_transit', 's90-arr') like '%arrived%', true);
select t.eq('s90: at Suez square, arrived, next is null', (select (j -> 0 #>> '{buses,0,state}') || '|' || (j -> 0 #>> '{buses,0,station}') || '|' || coalesce(j -> 0 #>> '{buses,0,next_station}', 'null') from (select t.sv90()::jsonb j) z), 'arrived|Suez square|null');
select t.eq('s90: output has only the allowed keys on a card and on a bus', (select (select string_agg(k, ',' order by k) from jsonb_object_keys(j -> 0) k) || '#' || (select string_agg(k, ',' order by k) from jsonb_object_keys(j -> 0 -> 'buses' -> 0) k) from (select t.sv90()::jsonb j) z),
  'buses,company_id,company_name,company_slug,currency,destination_name,lowest_fare,origin_name,running,service_id,service_name#next_station,state,station');
select t.eq('s90: no plate, no driver name anywhere in the output', (t.sv90() not like '%S90-1%' and t.sv90() not like '%secret%' and t.sv90() not like '%' || t.u(99051)::text || '%' and t.sv90() not like '%' || t.u(99041)::text || '%')::text, 'true');
select t.eq('s90: company scoping: B asks for A only gets nothing, A gets its own', t.fx90(null, $q$select count(*)::text from public.public_shuttle_services(t.u(102), 50)$q$) || '/' || t.fx90(null, $q$select count(*)::text from public.public_shuttle_services(t.u(101), 50) x where x.service_id = t.u(99021)$q$), '0/1');

-- eligibility: each gate hides it, and only that gate
update company_settings set booking_enabled = false where company_id = t.u(101);
select t.eq('s90: booking disabled -> hidden', t.sv90(), '[]');
update company_settings set booking_enabled = true where company_id = t.u(101);
update website_settings set is_published = false where company_id = t.u(101);
select t.eq('s90: website unpublished -> hidden', t.sv90(), '[]');
update website_settings set is_published = true where company_id = t.u(101);
update plan_entitlements set bool_value = false where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
select t.eq('s90: plan without the shuttle feature -> hidden', t.sv90(), '[]');
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update shuttle_services set is_active = false where id = t.u(99021);
select t.eq('s90: inactive service -> hidden', t.sv90(), '[]');
update shuttle_services set is_active = true where id = t.u(99021);
update routes set is_active = false where id = t.u(99001);
select t.eq('s90: inactive route -> hidden', t.sv90(), '[]');
update routes set is_active = true where id = t.u(99001);
update companies set status = 'suspended', suspended_at = now() where id = t.u(101);
select t.eq('s90: suspended company -> hidden', t.sv90(), '[]');
update companies set status = 'active', suspended_at = null where id = t.u(101);
select t.eq('s90: back to listed when every gate is open', (t.sv90() like '[{%')::text, 'true');

select t.eq('s90: out of service bus disappears from the list', (select count(*)::text from (select 1) z where t.x90(t.u(3), 'shuttle_set_out_of_service', t.ses90()::text, 'arrived', 'unit test', 's90-oos') not like 'ERR%'), '1');
select t.eq('s90: no bus listed once out of service, service still listed', (select jsonb_array_length(j -> 0 -> 'buses')::text || '|' || (j -> 0 ->> 'running') from (select t.sv90()::jsonb j) z), '0|false');

update plan_entitlements set bool_value = (select feat from s90_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s90_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select bmax from s90_saved) where key = 'max_buses' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select dmax from s90_saved) where key = 'max_drivers' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select rmax from s90_saved) where key = 'max_routes' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
update website_settings set is_published = (select pub from s90_web) where company_id = t.u(101) and (select had from s90_web);
delete from website_settings where company_id = t.u(101) and not (select had from s90_web);
