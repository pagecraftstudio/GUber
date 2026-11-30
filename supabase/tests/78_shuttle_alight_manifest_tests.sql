-- 78: Continuous Shuttle S5b (migration 0083): alight, manager close, the aboard guard, the driver manifest. Harness style.
-- Users: u(3) managerA, u(4) operations (operate), u(5) booking staff (confirm, NOT operate/drive), u(6) driver (linked to driver 8551 here), u(7) ownerB.
-- Customer u(8561). Own fixtures (ids 85xx): route 8501 (4 stations = positions 0..3), service 8521 (walk-ins on), bus 8541 (capacity 4), driver 8551 (user u6).
select t.as_admin();
delete from t.results where name like 's5b: %';
create temp table s5b_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.rl85() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.msg85(stmt text) returns text language plpgsql as $$ begin execute stmt; return 'no error'; exception when others then return sqlstate || ':' || sqlerrm; end $$;
create or replace function t.day85() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(8521) order by created_at desc limit 1 $$;
create or replace function t.sess85() returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(8541) order by created_at desc limit 1 $$;
create or replace function t.run85() returns uuid language sql security definer as $$ select current_run_id from public.shuttle_vehicle_sessions where id = t.sess85() $$;
create or replace function t.bk85(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.st85(k text) returns text language sql security definer as $$ select status from public.shuttle_bookings where request_key = k $$;
create or replace function t.bd85(k text, i int) returns uuid language sql security definer as $$
  select d.id from public.shuttle_boardings d join public.shuttle_tickets x on x.id = d.ticket_id where d.booking_id = t.bk85(k) and x.ticket_index = i $$;
create or replace function t.seg85() returns text language sql security definer as $$ select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = (select current_run_id from public.shuttle_vehicle_sessions where id = t.sess85()) $$;
create or replace function t.drift85() returns bigint language sql security definer as $$
  select (select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = t.day85()))
       + (select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = t.day85())) $$;
create or replace function t.nal85() returns bigint language sql security definer as $$ select count(*) from public.shuttle_alightings where session_id = t.sess85() $$;
create or replace function t.settok85(k text, i int, tok text) returns void language sql security definer as $$
  update public.shuttle_tickets set token_hash = app_private.ticket_token_hash(tok), token_issued_at = now() where booking_id = t.bk85(k) and ticket_index = i $$;
grant execute on function t.rl85(), t.msg85(text), t.day85(), t.sess85(), t.bk85(text), t.st85(text), t.bd85(text, int), t.run85(), t.seg85(), t.drift85(), t.nal85(), t.settok85(text, int, text) to authenticated, anon;

insert into auth.users (id, email) values (t.u(8561), 's5b8561@test.dev') on conflict do nothing;
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(8501), t.u(101), 'S5b route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(8511), t.u(101), t.u(8501), 'S5b A', 1, 'both'), (t.u(8512), t.u(101), t.u(8501), 'S5b B', 2, 'both'), (t.u(8513), t.u(101), t.u(8501), 'S5b C', 3, 'both'), (t.u(8514), t.u(101), t.u(8501), 'S5b D', 4, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(8521), t.u(101), t.u(8501), 'S5b Shuttle', 'forward', true, t.u(8511), true);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(8541), t.u(101), 'S5B-1', 4, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values (t.u(8551), t.u(101), t.u(6), 'S5b driver', '+201000085051', 'active');

select t.as_user(t.u(3));
select t.passes('s5b: manager starts the day (1 bus of 4 seats)', $$select public.shuttle_start_day(t.u(8521),
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date),
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8541), 'driver_id', t.u(8551), 'start_station_idx', 0, 'direction', 'forward')), 's5b-start')$$);
select t.as_admin();

-- 0. catalog -----------------------------------------------------------------------------------------------------------------------------------
select t.eq('s5b: tenant guard covers alightings', (select count(*) from app_private.tenant_guard_problems() where table_name = 'shuttle_alightings'), 0::bigint);
select t.eq('s5b: clients can only SELECT alightings, anon nothing', (select count(*) from information_schema.role_table_grants where table_schema = 'public' and table_name = 'shuttle_alightings'
  and ((grantee = 'authenticated' and privilege_type <> 'SELECT') or grantee in ('anon', 'PUBLIC'))), 0::bigint);
select t.eq('s5b: the three RPCs are granted to authenticated, not anon', (select count(*) filter (where grantee = 'authenticated') || '/' || count(*) filter (where grantee in ('anon', 'PUBLIC'))
  from information_schema.routine_privileges where routine_schema = 'public' and routine_name in ('shuttle_alight', 'shuttle_close_aboard', 'shuttle_driver_manifest')), '3/0');
select t.eq('s5b: the internal helper and the guard are not callable by clients', (select count(*) from information_schema.routine_privileges where routine_schema = 'app_private'
  and routine_name in ('shuttle_alight_rows', 'shuttle_session_aboard_guard') and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint);
select t.eq('s5b: RLS on, two read policies', (select relrowsecurity::text || '/' || (select count(*) from pg_policies where tablename = 'shuttle_alightings') from pg_class where oid = 'public.shuttle_alightings'::regclass), 'true/2');

-- 1. fill the bus at A: w1 A>B (1), w2 A>C (2), r1 A>C (1, a named customer) ----------------------------------------------------------------------
select t.rl85(); select t.as_user(t.u(6));
select t.passes('s5b: driver opens loading at A', $$select public.shuttle_open_loading(t.sess85(), 'ready', 's5b-ol1')$$);
select t.passes('s5b: walk-in w1 A to B', $$select public.shuttle_add_walk_in(t.sess85(), 1, 1, 'k85-w1')$$);
select t.passes('s5b: walk-in w2 A to C, 2 seats', $$select public.shuttle_add_walk_in(t.sess85(), 2, 2, 'k85-w2')$$);
select t.as_user(t.u(8561));
select t.passes('s5b: customer requests A to C', $$select public.shuttle_request_booking(t.run85(), 0, 2, 1, 'S5b Rider', '+201000085610', 'k85-r1')$$);
select t.as_admin(); select t.rl85(); select t.as_user(t.u(5));
select t.eq('s5b: staff confirms r1', (public.shuttle_decide_booking(t.bk85('k85-r1'), 'confirm', 'k85-d1') ->> 'outcome'), 'confirmed');
select t.as_admin();
select t.settok85('k85-r1', 1, 'tok85-r1-seat1-aaaaaaaaaaaaaaaa');
select t.rl85(); select t.as_user(t.u(6));
select t.eq('s5b: w1 boards (walk-in boarding)', (public.shuttle_board_walk_in(t.sess85(), t.bk85('k85-w1'), 's5b-bw1') ->> 'outcome'), 'boarded');
select t.eq('s5b: w2 boards (both seats)', (public.shuttle_board_walk_in(t.sess85(), t.bk85('k85-w2'), 's5b-bw2') ->> 'outcome'), 'boarded');
select t.eq('s5b: r1 boards by QR', (public.shuttle_board_ticket(t.sess85(), 'MALAKY:SHUTTLE:tok85-r1-seat1-aaaaaaaaaaaaaaaa', 's5b-br1') ->> 'outcome'), 'boarded');
select t.as_admin();
select t.eq('s5b: 4 seats aboard, counters 4,3,0 (w1 seg 0, w2 and r1 segs 0-1)', t.seg85() || '/' || t.drift85()::text, '4,3,0/0');

-- 2. manifest at A ----------------------------------------------------------------------------------------------------------------------------------
select t.rl85(); select t.as_user(t.u(6));
select t.eq('s5b: the driver''s manifest at A: 4 aboard, none still to board, none due here', (public.shuttle_driver_manifest(t.sess85()) ->> 'aboard_count') || '/'
  || jsonb_array_length(public.shuttle_driver_manifest(t.sess85()) -> 'boarding_here') || '/' || (select count(*) from jsonb_array_elements(public.shuttle_driver_manifest(t.sess85()) -> 'aboard') e where (e ->> 'due_here')::boolean), '4/0/0');
select t.eq('s5b: the manifest shows the customer name and Walk-in, never a phone', (public.shuttle_driver_manifest(t.sess85())::text like '%S5b Rider%')::text || '/' ||
  (public.shuttle_driver_manifest(t.sess85())::text like '%Walk-in%')::text || '/' || (public.shuttle_driver_manifest(t.sess85())::text ~ '\+2010')::text || '/' || (public.shuttle_driver_manifest(t.sess85())::text ~* 'phone')::text, 'true/true/false/false');
select t.eq('s5b: who gets off where: B 1, C 3', (select string_agg((e ->> 'name') || '=' || (e ->> 'seats'), ',' order by (e ->> 'pos')::int) from jsonb_array_elements(public.shuttle_driver_manifest(t.sess85()) -> 'alighting_by_station') e), 'S5b B=1,S5b C=3');
select t.eq('s5b: free seats ahead: 0,1,4', (select string_agg(e ->> 'free', ',' order by (e ->> 'from_pos')::int) from jsonb_array_elements(public.shuttle_driver_manifest(t.sess85()) -> 'free_ahead') e), '0,1,4');
select t.eq('s5e: every segment ahead names its destination station', (select bool_and((e ->> 'to_pos')::int = (e ->> 'from_pos')::int + 1 and coalesce(e ->> 'to_name', '') <> '') from jsonb_array_elements(public.shuttle_driver_manifest(t.sess85()) -> 'free_ahead') e), true);
select t.as_user(t.u(7));
select t.eq('s5b: company B owner cannot read the manifest (P0002)', t.msg85($$select public.shuttle_driver_manifest(t.sess85())$$), 'P0002:session not found');
select t.as_user(t.u(8561));
select t.eq('s5b: a customer cannot read the manifest (P0002)', t.msg85($$select public.shuttle_driver_manifest(t.sess85())$$), 'P0002:session not found');
select t.as_anon();
select t.eq('s5b: anon cannot call the manifest (42501)', substr(t.msg85($$select public.shuttle_driver_manifest(t.sess85())$$), 1, 6), '42501:');
select t.as_user(t.u(6)); select t.rl85();
select t.eq('s5b: alight while LOADING -> not_arrived', t.msg85($$select public.shuttle_alight(t.sess85(), null, 's5b-x1')$$), '23514:not_arrived');

-- 3. A -> B: w1 alights ---------------------------------------------------------------------------------------------------------------------------
select t.passes('s5b: depart A', $$select public.shuttle_depart(t.sess85(), 'loading', 's5b-dep1')$$);
select t.eq('s5b: alight in transit -> not_arrived', t.msg85($$select public.shuttle_alight(t.sess85(), null, 's5b-x2')$$), '23514:not_arrived');
select t.passes('s5b: arrive B', $$select public.shuttle_arrive(t.sess85(), 'in_transit', 's5b-arr1', null, null)$$);
select t.eq('s5b: manifest at B marks exactly the seat due here', (select count(*) from jsonb_array_elements(public.shuttle_driver_manifest(t.sess85()) -> 'aboard') e where (e ->> 'due_here')::boolean), 1::bigint);
select t.eq('s5b: loading cannot open while a seat due at B is aboard -> passengers_aboard', t.msg85($$select public.shuttle_open_loading(t.sess85(), 'arrived', 's5b-x3')$$), '23514:passengers_aboard');
select t.eq('s5b: a seat NOT due at B (w2) -> not_due_here', t.msg85($$select public.shuttle_alight(t.sess85(), array[t.bd85('k85-w2', 1)], 's5b-x4')$$), '23514:not_due_here');
select t.eq('s5b: an unknown boarding id -> invalid_boarding', t.msg85($$select public.shuttle_alight(t.sess85(), array[gen_random_uuid()], 's5b-x5')$$), '23514:invalid_boarding');
select t.eq('s5b: an empty id list is invalid input (22023)', t.msg85($$select public.shuttle_alight(t.sess85(), '{}', 's5b-x6')$$), '22023:invalid input');
select t.as_admin();
select t.eq('s5b: the refusals changed nothing', t.nal85()::text || '/' || t.st85('k85-w1') || '/' || t.seg85(), '0/boarded/4,3,0');
select t.rl85(); select t.as_user(t.u(6));
select t.eq('s5b: alight everyone due at B -> 1 seat, 1 booking completed', (public.shuttle_alight(t.sess85(), null, 's5b-al1') ->> 'alighted') || '/' || (public.shuttle_alight(t.sess85(), null, 's5b-al1') ->> 'completed_bookings'), '1/1');
select t.as_admin();
select t.eq('s5b: w1 is completed, its counter is released (3,3,0), no drift', t.st85('k85-w1') || '/' || t.seg85() || '/' || t.drift85()::text, 'completed/3,3,0/0');
select t.eq('s5b: the alighting row: normal, at B, at the B visit', (select kind || '/' || pos || '/' || (select station_idx from shuttle_station_visits where id = visit_id) from shuttle_alightings where booking_id = t.bk85('k85-w1')), 'normal/1/1');
select t.rl85(); select t.as_user(t.u(6));
select t.eq('s5b: replay of the same key -> replayed true, still 1 alighting', (public.shuttle_alight(t.sess85(), null, 's5b-al1') ->> 'replayed') || '/' || t.nal85()::text, 'true/1');
select t.eq('s5b: a NEW key with nobody left to alight -> nothing_to_alight, not an error', (public.shuttle_alight(t.sess85(), null, 's5b-al2') ->> 'outcome'), 'nothing_to_alight');
select t.eq('s5b: the same key on another action is a client bug (22023)', t.msg85($$select public.shuttle_open_loading(t.sess85(), 'arrived', 's5b-al1')$$), '22023:idempotency key already used by another action');
select t.passes('s5b: loading opens at B now', $$select public.shuttle_open_loading(t.sess85(), 'arrived', 's5b-ol2')$$);
select t.passes('s5b: depart B', $$select public.shuttle_depart(t.sess85(), 'loading', 's5b-dep2')$$);
select t.as_admin();
select t.eq('s5b: the leg B>C counts the 3 seats still aboard (w1 got off)', (select onboard_at_departure from shuttle_legs where session_id = t.sess85() and seq = 2), 3);

-- 4. at C: partial alight of w2, guard, manager close ---------------------------------------------------------------------------------------------
select t.rl85(); select t.as_user(t.u(6));
select t.passes('s5b: arrive C', $$select public.shuttle_arrive(t.sess85(), 'in_transit', 's5b-arr2', null, null)$$);
select t.eq('s5b: one seat of the party w2 gets off (specific id)', (public.shuttle_alight(t.sess85(), array[t.bd85('k85-w2', 1)], 's5b-al3') ->> 'alighted') || '/' || (public.shuttle_alight(t.sess85(), array[t.bd85('k85-w2', 1)], 's5b-al3') ->> 'completed_bookings'), '1/0');
select t.as_admin();
select t.eq('s5b: a partly alighted party stays boarded and keeps its counters', t.st85('k85-w2') || '/' || t.seg85() || '/' || t.drift85()::text, 'boarded/3,3,0/0');
select t.rl85(); select t.as_user(t.u(6));
select t.eq('s5b: the same seat again (new key) -> invalid_boarding (it is no longer aboard)', t.msg85($$select public.shuttle_alight(t.sess85(), array[t.bd85('k85-w2', 1)], 's5b-x7')$$), '23514:invalid_boarding');
select t.eq('s5b: loading still blocked: 2 seats due at C are aboard', t.msg85($$select public.shuttle_open_loading(t.sess85(), 'arrived', 's5b-x8')$$), '23514:passengers_aboard');
select t.eq('s5b: the driver cannot use the manager close -> P0002', t.msg85($$select public.shuttle_close_aboard(t.sess85(), 'passenger left bag', 's5b-x9')$$), 'P0002:session not found');
select t.as_user(t.u(5));
select t.eq('s5b: booking staff cannot either -> P0002', t.msg85($$select public.shuttle_close_aboard(t.sess85(), 'passenger left bag', 's5b-x10')$$), 'P0002:session not found');
select t.as_user(t.u(3)); select t.rl85();
select t.eq('s5b: the manager needs a reason (22023)', t.msg85($$select public.shuttle_close_aboard(t.sess85(), 'x', 's5b-x11')$$), '22023:invalid input');
select t.eq('s5b: manager closes what is left aboard: 2 seats (w2 seat 2 and r1), both bookings completed', (public.shuttle_close_aboard(t.sess85(), 'passengers left at the terminus', 's5b-cl1') ->> 'alighted') || '/'
  || (public.shuttle_close_aboard(t.sess85(), 'passengers left at the terminus', 's5b-cl1') ->> 'completed_bookings'), '2/2');
select t.as_admin();
select t.eq('s5b: both completed, every counter back to 0, no drift', t.st85('k85-w2') || '/' || t.st85('k85-r1') || '/' || t.seg85() || '/' || t.drift85()::text, 'completed/completed/0,0,0/0');
select t.eq('s5b: kinds: w1 normal, w2 seat1 normal, w2 seat2 + r1 manual_close', (select string_agg(kind, ',' order by alighted_at, kind) from shuttle_alightings where session_id = t.sess85()), 'normal,normal,manual_close,manual_close');
select t.eq('s5b: the manager close is in the audit log with its reason', (select count(*) from audit_logs where action = 'shuttle_session.close_aboard' and entity_id = t.sess85() and metadata ->> 'reason' = 'passengers left at the terminus'), 1::bigint);
select t.rl85(); select t.as_user(t.u(3));
select t.eq('s5b: the replay of the close answers replayed true', (public.shuttle_close_aboard(t.sess85(), 'passengers left at the terminus', 's5b-cl1') ->> 'replayed'), 'true');
select t.as_user(t.u(6));
select t.passes('s5b: loading opens at C now', $$select public.shuttle_open_loading(t.sess85(), 'arrived', 's5b-ol3')$$);

-- 5. end of session needs everyone off ---------------------------------------------------------------------------------------------------------
select t.passes('s5b: a walk-in C to D boards', $$select public.shuttle_add_walk_in(t.sess85(), 3, 1, 'k85-w3')$$);
select t.eq('s5b: and boards', (public.shuttle_board_walk_in(t.sess85(), t.bk85('k85-w3'), 's5b-bw3') ->> 'outcome'), 'boarded');
select t.as_user(t.u(3)); select t.rl85();
select t.eq('s5b: ending the session with a seat aboard -> passengers_aboard', t.msg85($$select public.shuttle_end_session(t.sess85(), 'loading', 's5b-end1')$$), '23514:passengers_aboard');
select t.eq('s5b: close the seat from LOADING state too', (public.shuttle_close_aboard(t.sess85(), 'end of day, rider left', 's5b-cl2') ->> 'alighted'), '1');
select t.passes('s5b: now the session ends', $$select public.shuttle_end_session(t.sess85(), 'loading', 's5b-end2')$$);

-- 6. append-only, uniqueness, isolation ----------------------------------------------------------------------------------------------------------
select t.as_admin();
select t.raises('s5b: an alighting cannot be updated', $$update shuttle_alightings set kind = 'normal'$$, '42501');
select t.raises('s5b: an alighting cannot be deleted', $$delete from shuttle_alightings$$, '42501');
select t.raises('s5b: alightings cannot be truncated', $$truncate shuttle_alightings$$, '42501');
select t.raises('s5b: a second alighting for the same boarding is impossible (unique)', $$insert into shuttle_alightings (company_id, boarding_id, ticket_id, booking_id, run_id, session_id, visit_id, pos, kind)
  select company_id, boarding_id, ticket_id, booking_id, run_id, session_id, visit_id, pos, 'normal' from shuttle_alightings limit 1$$, '23505');
select t.as_user(t.u(7));
select t.eq('s5b: company B owner sees no alightings of company A', (select count(*) from public.shuttle_alightings), 0::bigint);
select t.as_user(t.u(8561));
select t.eq('s5b: a customer sees no alightings', (select count(*) from public.shuttle_alightings), 0::bigint);
select t.as_user(t.u(5));
select t.eq('s5b: booking staff (shuttle.read) sees this session''s 5 alightings', (select count(*) from public.shuttle_alightings where session_id = t.sess85()), 5::bigint);
select t.as_admin();
select t.eq('s5b: final: no drift, every counter 0 for the run', t.drift85()::text || '/' || t.seg85(), '0/0,0,0');

-- 7. cleanup ---------------------------------------------------------------------------------------------------------------------------------------
select t.as_admin();
select t.rl85();
update drivers set user_id = null where id = t.u(8551);
update drivers set user_id = t.u(6) where id = (select u6_driver from s5b_saved);
update plan_entitlements set bool_value = (select feat from s5b_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s5b_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
