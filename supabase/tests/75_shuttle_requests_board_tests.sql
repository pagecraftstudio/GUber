-- 75: Continuous Shuttle S4d (migration 0080): the staff requests board (read side). Harness style.
-- Users: u(3) managerA (shuttle.read/confirm/operate + customers.read), u(4) operations (shuttle.read/operate, NO customers.read), u(5) booking staff (shuttle.read/confirm + customers.read),
-- u(6) driver (no shuttle.read), u(7) ownerB. Customers are fresh auth users u(8301), u(8302).
-- Own fixtures (ids 82xx): route 8201 (3 stations), service 8211, buses 8221/8222 (capacity 3), drivers 8231/8232. Run 1 = bus 8221, run 2 = bus 8222.
select t.as_admin();
delete from t.results where name like 's4d: %';
create temp table s4d_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');

create or replace function t.cnt75(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
create or replace function t.rl75() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.day75() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(8211) order by created_at desc limit 1 $$;
create or replace function t.run75(n int) returns uuid language sql security definer as $$ select id from public.shuttle_runs where day_id = t.day75() and run_no = n $$;
create or replace function t.sess75(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.bk75(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.board75() returns jsonb language sql as $$ select public.shuttle_requests_board(t.u(8211)) $$;
create or replace function t.row75(p_run int, p_key text) returns jsonb language sql as $$
  select e from jsonb_array_elements(t.board75() -> 'runs' -> (p_run - 1) -> 'bookings') e where e ->> 'id' = t.bk75(p_key)::text $$;
create or replace function t.req75(p_run int, p_from int, p_to int, p_seats int, p_key text, p_who int) returns text language sql as $$
  select 'select public.shuttle_request_booking(' || quote_literal(t.run75(p_run)) || ', ' || p_from || ', ' || p_to || ', ' || p_seats || ', ' || quote_literal('S4d Customer ' || p_who) || ', '
    || quote_literal('+2010008300' || p_who) || ', ' || quote_literal(p_key) || ')' $$;
grant execute on function t.cnt75(text), t.rl75(), t.day75(), t.run75(int), t.sess75(int), t.bk75(text), t.board75(), t.row75(int, text), t.req75(int, int, int, int, text, int) to authenticated, anon;

insert into auth.users (id, email) select t.u(n), 's4d' || n || '@test.dev' from generate_series(8301, 8302) n on conflict do nothing;
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(8201), t.u(101), 'S4d route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(8203), t.u(101), t.u(8201), 'S4d Campus', 1, 'both'), (t.u(8204), t.u(101), t.u(8201), 'S4d Mid', 2, 'both'), (t.u(8205), t.u(101), t.u(8201), 'S4d Port', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id) values (t.u(8211), t.u(101), t.u(8201), 'S4d Shuttle', 'forward', true, t.u(8203));
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(8221), t.u(101), 'S4D-1', 3, 'active'), (t.u(8222), t.u(101), 'S4D-2', 3, 'active');
insert into drivers (id, company_id, full_name, phone, status) values (t.u(8231), t.u(101), 'S4d Driver 1', '+201000083231', 'active'), (t.u(8232), t.u(101), 'S4d Driver 2', '+201000083232', 'active');

-- 0. catalog -----------------------------------------------------------------------------------------------------------------------------------
select t.eq('s4d: the two board RPCs are granted to authenticated and not to anon', (select count(*) filter (where grantee = 'authenticated') || '/' || count(*) filter (where grantee in ('anon', 'PUBLIC'))
  from information_schema.routine_privileges where routine_schema = 'public' and routine_name in ('shuttle_requests_board', 'shuttle_run_bookings')), '2/0');
select t.eq('s4d: the shared builder is not callable by clients', (select count(*) from information_schema.routine_privileges where routine_schema = 'app_private'
  and routine_name = 'shuttle_run_bookings_json' and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint);

-- 1. no day yet ----------------------------------------------------------------------------------------------------------------------------------
select t.as_user(t.u(3));
select t.eq('s4d: before the day starts the board is empty, not an error', (t.board75() -> 'day')::text || '/' || jsonb_array_length(t.board75() -> 'runs') || '/' || (t.board75() ->> 'pending'), 'null/0/0');
select t.passes('s4d: manager starts the day (2 buses of 3 seats)', $$select public.shuttle_start_day(t.u(8211),
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date),
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8221), 'driver_id', t.u(8231), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(8222), 'driver_id', t.u(8232), 'start_station_idx', 0, 'direction', 'forward')), 's4d-start-1')$$);
select t.eq('s4d: a fresh day lists both runs, no bookings, nothing pending', jsonb_array_length(t.board75() -> 'runs') || '/' || (t.board75() ->> 'pending') || '/' || jsonb_array_length(t.board75() -> 'runs' -> 0 -> 'bookings'), '2/0/0');
select t.eq('s4d: each run carries its bus, driver, free seats per hop and the gate state', (t.board75() -> 'runs' -> 0 ->> 'plate') || '/' || (t.board75() -> 'runs' -> 0 ->> 'driver_name') || '/' || jsonb_array_length(t.board75() -> 'runs' -> 0 -> 'hops')
  || '/' || (t.board75() -> 'runs' -> 0 -> 'hops' -> 0 ->> 'free') || '/' || (t.board75() -> 'runs' -> 0 ->> 'accepting'), 'S4D-1/S4d Driver 1/2/3/true');

-- 2. requests, preview, phone rule ---------------------------------------------------------------------------------------------------------------
select t.as_admin(); select t.rl75();
select t.as_user(t.u(8301));
select t.passes('s4d: customer 1 asks for 2 seats 0>2 on run 1', t.req75(1, 0, 2, 2, 'k75-r1', 1));
select t.as_user(t.u(8302));
select t.passes('s4d: customer 2 asks for 2 seats 0>1 on run 1', t.req75(1, 0, 1, 2, 'k75-r2', 2));
select t.passes('s4d: customer 2 asks for 1 seat 1>2 on run 2', t.req75(2, 1, 2, 1, 'k75-r3', 2));
select t.as_admin();
select t.as_user(t.u(3));
select t.eq('s4d: the oldest request is listed first', (t.board75() -> 'runs' -> 0 -> 'bookings' -> 0 ->> 'id'), t.bk75('k75-r1')::text);
select t.eq('s4d: pending counts every open request of the day', (t.board75() ->> 'pending') || '/' || (t.board75() -> 'runs' -> 0 ->> 'pending') || '/' || (t.board75() -> 'runs' -> 1 ->> 'pending'), '3/2/1');
select t.eq('s4d: the preview says r1 fits (3 free on 0>2) and can still board', (t.row75(1, 'k75-r1') ->> 'free_on_span') || '/' || (t.row75(1, 'k75-r1') ->> 'fits') || '/' || (t.row75(1, 'k75-r1') ->> 'can_board'), '3/true/true');
select t.eq('s4d: station names follow the travel direction', (t.row75(1, 'k75-r1') ->> 'from_name') || '>' || (t.row75(1, 'k75-r1') ->> 'to_name'), 'S4d Campus>S4d Port');
select t.eq('s4d: a request holds no seat (hops all free)', (select string_agg(h ->> 'taken', ',') from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'hops') h), '0,0');
select t.eq('s4d: manager sees the customer name and phone', (t.row75(1, 'k75-r1') ->> 'customer_name') || '/' || (t.row75(1, 'k75-r1') ->> 'customer_phone') || '/' || (t.board75() ->> 'can_see_phone'), 'S4d Customer 1/+20100083001/true');
select t.as_user(t.u(4));
select t.eq('s4d: operations (no customers.read) sees the name but never the phone', (t.row75(1, 'k75-r1') ->> 'customer_name') || '/' || coalesce(t.row75(1, 'k75-r1') ->> 'customer_phone', 'none') || '/' || (t.board75() ->> 'can_see_phone'), 'S4d Customer 1/none/false');
select t.eq('s4d: the phone number is nowhere in the answer for that role', position('+2010008300' in t.board75()::text), 0);
select t.as_user(t.u(5));
select t.eq('s4d: booking staff (customers.read) sees the phone', (t.row75(1, 'k75-r1') ->> 'customer_phone'), '+20100083001');

-- 3. the preview follows confirmed seats; the real decision is the old RPC ------------------------------------------------------------------------
select t.as_admin(); select t.rl75(); select t.as_user(t.u(5));
select t.eq('s4d: confirming r1 (2 seats 0>2) works as before', (public.shuttle_decide_booking(t.bk75('k75-r1'), 'confirm', 'k75-d1') ->> 'outcome'), 'confirmed');
select t.eq('s4d: hops now show 2 taken and 1 free on both hops', (select string_agg((h ->> 'taken') || '/' || (h ->> 'free'), ',') from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'hops') h), '2/1,2/1');
select t.eq('s4d: the preview of r2 (2 seats on 0>1) now says it will not fit (1 free)', (t.row75(1, 'k75-r2') ->> 'free_on_span') || '/' || (t.row75(1, 'k75-r2') ->> 'fits'), '1/false');
select t.eq('s4d: r1 shows who confirmed it, when, and its 2 live tickets', coalesce(t.row75(1, 'k75-r1') ->> 'decided_by_name', 'none') <> 'none' and (t.row75(1, 'k75-r1') ->> 'decided_at') is not null, true);
select t.eq('s4d: tickets are counted per seat', (t.row75(1, 'k75-r1') ->> 'live_tickets'), '2');
select t.eq('s4d: a request has no tickets', (t.row75(1, 'k75-r2') ->> 'live_tickets'), '0');
select t.eq('s4d: confirmed bookings are listed after the open requests', (t.board75() -> 'runs' -> 0 -> 'bookings' -> 0 ->> 'id'), t.bk75('k75-r2')::text);

-- 4. who may read ---------------------------------------------------------------------------------------------------------------------------------
select t.as_user(t.u(7));
select t.raises('s4d: another company cannot read this board (same answer as unknown)', $$select public.shuttle_requests_board(t.u(8211))$$, 'P0002');
select t.raises('s4d: another company cannot read this run', $$select public.shuttle_run_bookings(t.run75(1))$$, 'P0002');
select t.as_user(t.u(6));
select t.raises('s4d: a driver without shuttle.read cannot read the board', $$select public.shuttle_requests_board(t.u(8211))$$, 'P0002');
select t.as_user(t.u(8301));
select t.raises('s4d: a customer cannot read the board', $$select public.shuttle_requests_board(t.u(8211))$$, 'P0002');
select t.raises('s4d: a customer cannot read a run list', $$select public.shuttle_run_bookings(t.run75(1))$$, 'P0002');
select t.as_user(t.u(3));
select t.raises('s4d: an unknown service is P0002', $$select public.shuttle_requests_board(gen_random_uuid())$$, 'P0002');
select t.raises('s4d: an unknown run is P0002', $$select public.shuttle_run_bookings(gen_random_uuid())$$, 'P0002');
select t.as_anon();
select t.raises('s4d: anon cannot call the board', $$select public.shuttle_requests_board(t.u(8211))$$, '42501');
select t.raises('s4d: anon cannot call the run list', $$select public.shuttle_run_bookings(t.run75(1))$$, '42501');

-- 5. the run list is the same rows; walk-ins; departure ------------------------------------------------------------------------------------------
select t.as_user(t.u(3));
select t.eq('s4d: shuttle_run_bookings returns the same bookings as the board for that run', (select string_agg(e ->> 'id', ',' order by e ->> 'id') from jsonb_array_elements(public.shuttle_run_bookings(t.run75(1))) e),
  (select string_agg(e ->> 'id', ',' order by e ->> 'id') from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'bookings') e));
select t.as_admin(); select t.rl75(); select t.as_user(t.u(4));
select t.passes('s4d: operations opens loading on bus 1', $$select public.shuttle_open_loading(t.sess75(8221), 'ready', 'k75-ol1')$$);
select t.eq('s4d: a walk-in for the last free seat is confirmed', (public.shuttle_add_walk_in(t.sess75(8221), 1, 1, 'k75-w1') ->> 'outcome'), 'confirmed');
select t.as_user(t.u(3));
select t.eq('s4d: the walk-in is on the board as a confirmed walk_in with no customer, no phone and one ticket', (select (e ->> 'source') || '/' || (e ->> 'status') || '/' || coalesce(e ->> 'customer_name', 'none') || '/' || coalesce(e ->> 'customer_phone', 'none') || '/' || (e ->> 'live_tickets')
  from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'bookings') e where e ->> 'source' = 'walk_in'), 'walk_in/confirmed/none/none/1');
select t.eq('s4d: hop 0 is now full (3 taken, 0 free)', (t.board75() -> 'runs' -> 0 -> 'hops' -> 0 ->> 'free') || '/' || (t.board75() -> 'runs' -> 0 -> 'hops' -> 0 ->> 'taken'), '0/3');
select t.as_admin(); select t.rl75(); select t.as_user(t.u(4));
select t.passes('s4d: loading closes', $$select public.shuttle_close_loading(t.sess75(8221), 'loading', 'k75-cl1')$$);
select t.passes('s4d: the bus departs', $$select public.shuttle_depart(t.sess75(8221), 'loading', 'k75-dp1')$$);
select t.as_user(t.u(3));
select t.eq('s4d: after departure nothing at the left station can board any more', (select string_agg(distinct (e ->> 'status') || ':' || (e ->> 'can_board'), ',' order by (e ->> 'status') || ':' || (e ->> 'can_board'))
  from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'bookings') e), 'expired:false,no_show:false');
select t.eq('s4d: the sweep result is visible: r1 and the walk-in are no_show, r2 expired', (select string_agg((e ->> 'status'), ',' order by e ->> 'status') from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'bookings') e), 'expired,no_show,no_show');
select t.eq('s4d: closed bookings no longer count as pending', (t.board75() -> 'runs' -> 0 ->> 'pending') || '/' || (t.board75() ->> 'pending'), '0/1');
select t.eq('s4d: voided tickets are not counted as live', (select sum((e ->> 'live_tickets')::int) from jsonb_array_elements(t.board75() -> 'runs' -> 0 -> 'bookings') e), 0::bigint);

-- 6. the board is read only ------------------------------------------------------------------------------------------------------------------------
select t.eq('s4d: the board RPCs are stable (cannot write)', (select count(*) from pg_proc where proname in ('shuttle_requests_board', 'shuttle_run_bookings', 'shuttle_run_bookings_json') and provolatile = 's'), 3::bigint);

-- restore -------------------------------------------------------------------------------------------------------------------------------------------
select t.as_admin();
update plan_entitlements set bool_value = (select feat from s4d_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s4d_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
select t.rl75();
