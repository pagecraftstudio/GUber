-- 76: Continuous Shuttle (migration 0081): walk-ins respect allow_walk_in; the flag is visible on the board and the vehicle screen. Harness style.
-- Users: u(3) managerA, u(4) operations (shuttle.operate, no confirm). Own fixtures (ids 83xx): two routes of 3 stops, service 8311 (walk-ins ON) and 8312 (OFF), one bus + driver each.
select t.as_admin();
delete from t.results where name like 's81: %';
create temp table s81_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');

create or replace function t.rl81() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.sess81(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.day81(s int) returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(s) order by created_at desc limit 1 $$;
grant execute on function t.rl81(), t.sess81(int), t.day81(int) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(8301), t.u(101), 'S81 route on', 'A', 'B'), (t.u(8302), t.u(101), 'S81 route off', 'A', 'B');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type)
  select t.u(8300 + r * 10 + s), t.u(101), t.u(8300 + r), 'S81 stop ' || r || '-' || s, s, 'both' from generate_series(1, 2) r, generate_series(1, 3) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values
  (t.u(8311), t.u(101), t.u(8301), 'S81 On', 'forward', true, true), (t.u(8312), t.u(101), t.u(8302), 'S81 Off', 'forward', true, false);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(8321), t.u(101), 'S81-1', 3, 'active'), (t.u(8322), t.u(101), 'S81-2', 3, 'active');
insert into drivers (id, company_id, full_name, phone, status) values (t.u(8331), t.u(101), 'S81 Driver 1', '+201000083331', 'active'), (t.u(8332), t.u(101), 'S81 Driver 2', '+201000083332', 'active');

select t.as_user(t.u(3));
select t.passes('s81: day for the service with walk-ins ON', $$select public.shuttle_start_day(t.u(8311), (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8321), 'driver_id', t.u(8331), 'start_station_idx', 0, 'direction', 'forward')), 's81-day-on')$$);
select t.passes('s81: day for the service with walk-ins OFF', $$select public.shuttle_start_day(t.u(8312), (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8322), 'driver_id', t.u(8332), 'start_station_idx', 0, 'direction', 'forward')), 's81-day-off')$$);

-- the flag is shown ------------------------------------------------------------------------------------------------------------------------------
select t.eq('s81: the board says walk-ins are allowed for the ON service', (public.shuttle_requests_board(t.u(8311)) -> 'day' ->> 'allow_walk_in'), 'true');
select t.eq('s81: the board says walk-ins are not allowed for the OFF service', (public.shuttle_requests_board(t.u(8312)) -> 'day' ->> 'allow_walk_in'), 'false');
select t.eq('s81: the vehicle screen carries the flag (ON / OFF)', (public.shuttle_vehicle_detail(t.sess81(8321)) -> 'session' ->> 'walk_in_allowed') || '/' || (public.shuttle_vehicle_detail(t.sess81(8322)) -> 'session' ->> 'walk_in_allowed'), 'true/false');

-- the rule is enforced ---------------------------------------------------------------------------------------------------------------------------
select t.as_admin(); select t.rl81(); select t.as_user(t.u(4));
select t.passes('s81: bus ON opens loading', $$select public.shuttle_open_loading(t.sess81(8321), 'ready', 's81-ol-on')$$);
select t.passes('s81: bus OFF opens loading', $$select public.shuttle_open_loading(t.sess81(8322), 'ready', 's81-ol-off')$$);
select t.raises('s81: a walk-in on the OFF service is refused (23514)', $$select public.shuttle_add_walk_in(t.sess81(8322), 1, 1, 's81-w-off')$$, '23514');
select t.eq('s81: the refusal left no booking, no ticket and no seat', (select count(*) from public.shuttle_bookings where request_key = 's81-w-off')::text || '/' ||
  (select coalesce(sum(confirmed_seats), 0) from public.shuttle_run_segments where run_id in (select id from public.shuttle_runs where day_id = t.day81(8312)))::text, '0/0');
select t.eq('s81: a walk-in on the ON service still works', (public.shuttle_add_walk_in(t.sess81(8321), 2, 1, 's81-w-on') ->> 'outcome'), 'confirmed');
select t.eq('s81: and it still issues one ticket', (select count(*) from public.shuttle_tickets where booking_id = (select id from public.shuttle_bookings where request_key = 's81-w-on')), 1::bigint);

-- snapshot rule and fail-closed --------------------------------------------------------------------------------------------------------------
select t.as_admin();
update shuttle_services set allow_walk_in = false where id = t.u(8311);
select t.as_user(t.u(4)); select t.rl81();
select t.eq('s81: switching the service off does not change a day already open (snapshot)', (public.shuttle_add_walk_in(t.sess81(8321), 2, 1, 's81-w-on2') ->> 'outcome'), 'confirmed');
select t.as_admin();
select t.raises('s81: the day snapshot cannot be edited, so the flag cannot change under an open day', $$update shuttle_operating_days set config = jsonb_set(config, '{allow_walk_in}', 'false') where id = t.day81(8311)$$, '23514');
select t.as_user(t.u(4)); select t.rl81();
select t.eq('s81: a replay of a walk-in that already exists is still answered', (public.shuttle_add_walk_in(t.sess81(8321), 2, 1, 's81-w-on') ->> 'replayed'), 'true');

-- grants unchanged ----------------------------------------------------------------------------------------------------------------------------------
select t.eq('s81: the walk-in RPC is still granted to authenticated only', (select count(*) filter (where grantee = 'authenticated') || '/' || count(*) filter (where grantee in ('anon', 'PUBLIC'))
  from information_schema.routine_privileges where routine_schema = 'public' and routine_name = 'shuttle_add_walk_in'), '1/0');

select t.as_admin();
update plan_entitlements set bool_value = (select feat from s81_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s81_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
select t.rl81();
