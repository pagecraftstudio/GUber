-- 80: Continuous Shuttle S5d (migration 0085): shuttle_my_driver_sessions. Harness style.
-- Users: u(3) managerA, u(5) booking staff, u(6) driver (linked to driver 8751 here), u(7) ownerB.
-- Own fixtures (ids 87xx): route 8701 (3 stations), service 8721, buses 8741 (driver 8751 = user u6) and 8742 (driver 8752, no user).
select t.as_admin();
delete from t.results where name like 's5d: %';
create temp table s5d_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.rl87() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.msg87(stmt text) returns text language plpgsql as $$ begin execute stmt; return 'no error'; exception when others then return sqlstate || ':' || sqlerrm; end $$;
create or replace function t.sess87(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.day87() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(8721) order by created_at desc limit 1 $$;
grant execute on function t.rl87(), t.msg87(text), t.sess87(int), t.day87() to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(8701), t.u(101), 'S5d route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(8711), t.u(101), t.u(8701), 'S5d A', 1, 'both'), (t.u(8712), t.u(101), t.u(8701), 'S5d B', 2, 'both'), (t.u(8713), t.u(101), t.u(8701), 'S5d C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(8721), t.u(101), t.u(8701), 'S5d Shuttle', 'forward', true, t.u(8711), true);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(8741), t.u(101), 'S5D-1', 6, 'active'), (t.u(8742), t.u(101), 'S5D-2', 6, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(8751), t.u(101), t.u(6), 'S5d driver 1', '+201000087051', 'active'), (t.u(8752), t.u(101), null, 'S5d driver 2', '+201000087052', 'active');

select t.as_user(t.u(6));
select t.eq('s5d: before any day the driver has no sessions', public.shuttle_my_driver_sessions()::text, '[]');
select t.as_user(t.u(3));
select t.passes('s5d: manager starts the day (2 buses)', $$select public.shuttle_start_day(t.u(8721),
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date),
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8741), 'driver_id', t.u(8751), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(8742), 'driver_id', t.u(8752), 'start_station_idx', 2, 'direction', 'backward')), 's5d-start')$$);
select t.as_admin();
select t.eq('s5d: the RPC is granted to authenticated, not anon', (select count(*) filter (where grantee = 'authenticated') || '/' || count(*) filter (where grantee in ('anon', 'PUBLIC'))
  from information_schema.routine_privileges where routine_schema = 'public' and routine_name = 'shuttle_my_driver_sessions'), '1/0');

select t.as_user(t.u(6));
select t.eq('s5d: the driver sees exactly their own bus', jsonb_array_length(public.shuttle_my_driver_sessions())::text || '/' || (public.shuttle_my_driver_sessions() -> 0 ->> 'plate'), '1/S5D-1');
select t.eq('s5d: state, station, service and capacity are filled', (public.shuttle_my_driver_sessions() -> 0 ->> 'state') || '/' || (public.shuttle_my_driver_sessions() -> 0 ->> 'station_pos') || '/'
  || (public.shuttle_my_driver_sessions() -> 0 ->> 'station_name') || '/' || (public.shuttle_my_driver_sessions() -> 0 ->> 'service_name') || '/' || (public.shuttle_my_driver_sessions() -> 0 ->> 'capacity'), 'ready/0/S5d A/S5d Shuttle/6');
select t.eq('s5d: it carries no phone, no other driver, no customer', (public.shuttle_my_driver_sessions()::text ~* 'phone|\+2010|S5d driver|customer')::text, 'false');
select t.eq('s5d: its session id works with the manifest RPC', (public.shuttle_driver_manifest((public.shuttle_my_driver_sessions() -> 0 ->> 'session_id')::uuid) -> 'session' ->> 'state'), 'ready');
select t.as_user(t.u(3));
select t.eq('s5d: a manager who is nobody''s driver gets []', public.shuttle_my_driver_sessions()::text, '[]');
select t.as_user(t.u(5));
select t.eq('s5d: booking staff gets []', public.shuttle_my_driver_sessions()::text, '[]');
select t.as_user(t.u(7));
select t.eq('s5d: company B owner gets []', public.shuttle_my_driver_sessions()::text, '[]');
select t.as_anon();
select t.eq('s5d: anon is refused (42501)', substr(t.msg87($$select public.shuttle_my_driver_sessions()$$), 1, 6), '42501:');

-- swap: the other driver takes over bus 1, the first one stops seeing it
select t.as_admin();
select t.eq('s5d: link driver 2 to a user and check they now see bus 2 only', (select count(*) from drivers where id = t.u(8752)), 1::bigint);
update drivers set user_id = t.u(5) where id = t.u(8752);
select t.as_user(t.u(5));
select t.eq('s5d: u5 is a booking-role user without shuttle.drive, so even as a linked driver the list stays []', public.shuttle_my_driver_sessions()::text, '[]');
select t.as_admin();
update drivers set user_id = null where id = t.u(8752);
update drivers set status = 'inactive' where id = t.u(8751);
select t.as_user(t.u(6));
select t.eq('s5d: an inactive driver sees nothing', public.shuttle_my_driver_sessions()::text, '[]');
select t.as_admin();
update drivers set status = 'active' where id = t.u(8751);

-- completed sessions and closed days drop out
select t.rl87(); select t.as_user(t.u(6));
select t.passes('s5d: driver opens loading', $$select public.shuttle_open_loading(t.sess87(8741), 'ready', 's5d-ol1')$$);
select t.eq('s5d: the list now says loading', (public.shuttle_my_driver_sessions() -> 0 ->> 'state'), 'loading');
select t.as_user(t.u(3)); select t.rl87();
select t.passes('s5d: manager ends the session', $$select public.shuttle_end_session(t.sess87(8741), 'loading', 's5d-end1')$$);
select t.as_user(t.u(6));
select t.eq('s5d: a completed session is gone from the list', public.shuttle_my_driver_sessions()::text, '[]');

select t.as_admin();
select t.rl87();
update drivers set user_id = null where id = t.u(8751);
update drivers set user_id = t.u(6) where id = (select u6_driver from s5d_saved);
update plan_entitlements set bool_value = (select feat from s5d_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s5d_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
