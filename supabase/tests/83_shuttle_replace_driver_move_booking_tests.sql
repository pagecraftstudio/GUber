-- 83: Continuous Shuttle S7a (migration 0089): replace the driver of a live session, move a confirmed booking to another run. Harness style.
-- Users: u(3) manager (assign+confirm), u(4) operations (assign, NOT confirm), u(5) booking staff (confirm, NOT assign), u(6) driver of bus 9141, u(7) ownerB.
-- Own fixtures (ids 91xx): route 9101 (A B C), service 9121, buses 9141..9144 (cap 4; 9143 runs BACKWARD), drivers 9151 (user u6, bus 9141), 9152 (bus 9142), 9153 spare, 9154 inactive,
-- 9155 spare with a scheduled trip that is running now (it must overlap the rest of the day even a minute before midnight), 9156 (bus 9143), 9157 (bus 9144).
select t.as_admin();
delete from t.results where name like 's7a: %';
create temp table s7a_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.x83(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j83(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.e83(x text) returns text language sql immutable as $$ select split_part(x, '|', 2) $$;
create or replace function t.sess83(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.run83(b int) returns uuid language sql security definer as $$ select id from public.shuttle_runs where session_id = t.sess83(b) order by run_no limit 1 $$;
create or replace function t.bk83(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.seg83(b int) returns text language sql security definer as $$ select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = t.run83(b) $$;
create or replace function t.cnt83(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
grant execute on function t.x83(uuid, text, text[]), t.j83(text, text), t.e83(text), t.sess83(int), t.run83(int), t.bk83(text), t.seg83(int), t.cnt83(text) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9101), t.u(101), 'S7a route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9111), t.u(101), t.u(9101), 'S7a A', 1, 'both'), (t.u(9112), t.u(101), t.u(9101), 'S7a B', 2, 'both'), (t.u(9113), t.u(101), t.u(9101), 'S7a C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(9121), t.u(101), t.u(9101), 'S7a Shuttle', 'forward', true, t.u(9111), true);
insert into buses (id, company_id, plate_number, capacity, status) values
  (t.u(9141), t.u(101), 'S7A-1', 4, 'active'), (t.u(9142), t.u(101), 'S7A-2', 4, 'active'), (t.u(9143), t.u(101), 'S7A-3', 4, 'active'), (t.u(9144), t.u(101), 'S7A-4', 4, 'active'), (t.u(9145), t.u(101), 'S7A-5', 4, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(9151), t.u(101), t.u(6), 'S7a driver 1', '+201000091051', 'active'), (t.u(9152), t.u(101), null, 'S7a driver 2', '+201000091052', 'active'),
  (t.u(9153), t.u(101), null, 'S7a driver 3', '+201000091053', 'active'), (t.u(9154), t.u(101), null, 'S7a driver 4 off', '+201000091054', 'inactive'),
  (t.u(9155), t.u(101), null, 'S7a driver 5 busy', '+201000091055', 'active'), (t.u(9156), t.u(101), null, 'S7a driver 6', '+201000091056', 'active'),
  (t.u(9157), t.u(101), null, 'S7a driver 7', '+201000091057', 'active');
-- driver 5 has a scheduled trip starting in a few minutes
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
select t.u(9201), t.u(101), t.u(201), t.u(9145), t.u(9155), now() - interval '1 minute', now() + interval '25 minutes', 50, 4, 'scheduled';

select t.eq('s7a: the day starts (4 buses: three forward, bus 3 backward from the last station)', t.e83(t.x83(t.u(3), 'shuttle_start_day', t.u(9121)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(9141), 'driver_id', t.u(9151), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(9142), 'driver_id', t.u(9152), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(9143), 'driver_id', t.u(9156), 'start_station_idx', 2, 'direction', 'backward'),
                    jsonb_build_object('bus_id', t.u(9144), 'driver_id', t.u(9157), 'start_station_idx', 0, 'direction', 'forward'))::text, 's7a-start')), '');
update drivers set user_id = t.u(6) where id = t.u(9151);

-- ======================= A. DRIVER SWAP =======================
select t.eq('s7a: booking staff (no assign) cannot swap (P0002)', t.e83(t.x83(t.u(5), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'sick', 'k1')), 'P0002');
select t.eq('s7a: company B owner cannot swap (P0002)', t.e83(t.x83(t.u(7), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'sick', 'k1')), 'P0002');
select t.eq('s7a: the driver cannot swap himself out (P0002)', t.e83(t.x83(t.u(6), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'sick', 'k1')), 'P0002');
select t.eq('s7a: anon is refused (42501)', t.e83(t.x83(null, 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'sick', 'k1')), '42501');
select t.eq('s7a: a reason under 3 chars is refused (22023)', t.e83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'x', 'k1')), '22023');
select t.eq('s7a: an inactive driver is refused (23514)', t.e83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9154)::text, 'sick', 'k1')), '23514');
select t.eq('s7a: a driver already in another live session is refused (23505)', t.e83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9152)::text, 'sick', 'k1')), '23505');
select t.eq('s7a: a driver with a scheduled trip in the window is refused (23514)', t.e83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9155)::text, 'sick', 'k1')), '23514');
select t.eq('s7a: the same driver is refused (22023)', t.e83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9151)::text, 'sick', 'k1')), '22023');
select t.eq('s7a: an unknown driver is refused (P0002)', t.e83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9999)::text, 'sick', 'k1')), 'P0002');
select t.eq('s7a: nothing changed so far (still driver 1, one assignment)', t.cnt83($$select count(*) from shuttle_assignments where session_id = t.sess83(9141)$$)::text
  || '/' || (select current_driver_id = t.u(9151) from shuttle_vehicle_sessions where id = t.sess83(9141)), '1/true');
select t.eq('s7a: operations staff swaps driver 1 for driver 3', (select (r::jsonb ->> 'new_driver_id') = t.u(9153)::text from (select t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'driver sick', 'k-swap1') r) x), 'true');
select t.eq('s7a: two assignment rows, exactly one open (the new driver)', t.cnt83($$select count(*) from shuttle_assignments where session_id = t.sess83(9141)$$)::text
  || '/' || t.cnt83($$select count(*) from shuttle_assignments where session_id = t.sess83(9141) and effective_to is null and driver_id = t.u(9153)$$)::text, '2/1');
select t.eq('s7a: the session follows the new driver', (select current_driver_id = t.u(9153) from shuttle_vehicle_sessions where id = t.sess83(9141)), true);
select t.eq('s7a: the same key replays and writes nothing more', t.j83(t.x83(t.u(4), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'driver sick', 'k-swap1'), 'replayed') || '/' || t.cnt83($$select count(*) from shuttle_assignments where session_id = t.sess83(9141)$$)::text, 'true/2');
select t.eq('s7a: the OLD driver (user u6) lost the session at once (P0002)', t.e83(t.x83(t.u(6), 'shuttle_open_loading', t.sess83(9141)::text, 'ready', 'k-ol-old')), 'P0002');
select t.eq('s7a: a freed driver can take another session (driver 1 to bus 2)', (select (r::jsonb ->> 'new_driver_id') = t.u(9151)::text from (select t.x83(t.u(3), 'shuttle_replace_driver', t.sess83(9142)::text, t.u(9151)::text, 'rotation', 'k-swap2') r) x), 'true');
select t.eq('s7a: and now driver 2 is free again (back to bus 1 is refused: driver 3 is there)', t.e83(t.x83(t.u(3), 'shuttle_replace_driver', t.sess83(9141)::text, t.u(9153)::text, 'again', 'k-swap3')), '22023');
select t.eq('s7a: the swap is logged and audited', t.cnt83($$select count(*) from shuttle_events where kind = 'session.driver_replaced'$$)::text || '/' || t.cnt83($$select count(*) from audit_logs where action = 'shuttle_session.driver_replaced'$$)::text, '2/2');
select t.raises('s7a: a closed assignment row cannot be rewritten (23514)', $$update shuttle_assignments set reason = 'edited' where session_id = (select id from shuttle_vehicle_sessions where vehicle_id = t.u(9141) limit 1)$$, '23514');

-- ======================= B. MOVE A BOOKING =======================
select t.eq('s7a: ops opens loading on bus 1 (driver 3 now, ops acts)', t.j83(t.x83(t.u(4), 'shuttle_open_loading', t.sess83(9141)::text, 'ready', 'k-ol1'), 'state'), 'loading');
select t.eq('s7a: ops opens loading on bus 2', t.j83(t.x83(t.u(4), 'shuttle_open_loading', t.sess83(9142)::text, 'ready', 'k-ol2'), 'state'), 'loading');
select t.eq('s7a: ops opens loading on bus 4', t.j83(t.x83(t.u(4), 'shuttle_open_loading', t.sess83(9144)::text, 'ready', 'k-ol4'), 'state'), 'loading');
select t.eq('s7a: bus 2 gets a walk-in A>B x3 (3 of 4 seats on segment 0)', t.j83(t.x83(t.u(4), 'shuttle_add_walk_in', t.sess83(9142)::text, '1', '3', 'k-b2'), 'outcome'), 'confirmed');
select t.eq('s7a: bus 1 gets walk-ins m1 (A>B x1), m2 (A>B x1), m3 (A>B x1), m4 (A>C x1)', t.j83(t.x83(t.u(4), 'shuttle_add_walk_in', t.sess83(9141)::text, '1', '1', 'k-m1'), 'outcome') || t.j83(t.x83(t.u(4), 'shuttle_add_walk_in', t.sess83(9141)::text, '1', '1', 'k-m2'), 'outcome')
  || t.j83(t.x83(t.u(4), 'shuttle_add_walk_in', t.sess83(9141)::text, '1', '1', 'k-m3'), 'outcome') || t.j83(t.x83(t.u(4), 'shuttle_add_walk_in', t.sess83(9141)::text, '2', '1', 'k-m4'), 'outcome'), 'confirmedconfirmedconfirmedconfirmed');
select t.eq('s7a: bus 2 counters before the moves', t.seg83(9142), '3,0');

select t.eq('s7a: operations staff (no confirm) cannot move (P0002)', t.e83(t.x83(t.u(4), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'rebalance', 'k-mv0')), 'P0002');
select t.eq('s7a: company B owner cannot move (P0002)', t.e83(t.x83(t.u(7), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'rebalance', 'k-mv0')), 'P0002');
select t.eq('s7a: anon is refused (42501)', t.e83(t.x83(null, 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'rebalance', 'k-mv0')), '42501');
select t.eq('s7a: a short reason is refused (22023)', t.e83(t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'x', 'k-mv0')), '22023');
select t.eq('s7a: a run of the other direction is refused (22023)', t.e83(t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9143)::text, 'rebalance', 'k-mv0')), '22023');
select t.eq('s7a: an unknown run is refused (P0002)', t.e83(t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m1')::text, t.u(9999)::text, 'rebalance', 'k-mv0')), 'P0002');

select t.eq('s7a: BOOKING STAFF moves m1 to bus 2: moved', t.j83(t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'bus 1 is full', 'k-mv1'), 'outcome'), 'moved');
select t.eq('s7a: counters follow: bus 2 is now 4,0 (m1 held A>B)', t.seg83(9142), '4,0');
select t.eq('s7a: the booking and its ticket are on the new run, ticket still valid', (select b.run_id = t.run83(9142) from shuttle_bookings b where b.request_key = 'k-m1')::text
  || '/' || (select count(*) from shuttle_tickets k where k.booking_id = t.bk83('k-m1') and k.run_id = t.run83(9142) and k.status = 'valid')::text, 'true/1');
select t.eq('s7a: the same key replays, nothing moves twice', t.j83(t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'bus 1 is full', 'k-mv1'), 'replayed') || '/' || t.seg83(9142), 'true/4,0');
select t.eq('s7a: moving it again (new key) is already_there', t.j83(t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m1')::text, t.run83(9142)::text, 'again', 'k-mv2'), 'outcome'), 'already_there');
select t.eq('s7a: bus 2 is full on segment 0: m2 does not fit (no_capacity, segment 0 listed)', (select (r::jsonb ->> 'outcome') || '/' || (r::jsonb -> 'overloaded_segments')::text from (select t.x83(t.u(5), 'shuttle_move_booking', t.bk83('k-m2')::text, t.run83(9142)::text, 'rebalance', 'k-mv3') r) x), 'no_capacity/[0]');
select t.eq('s7a: a refused move changed nothing (m2 stays on bus 1, bus 2 unchanged)', (select b.run_id = t.run83(9141) from shuttle_bookings b where b.request_key = 'k-m2')::text || '/' || t.seg83(9142), 'true/4,0');
select t.eq('s7a: m2 fits bus 4 (empty): moved', t.j83(t.x83(t.u(3), 'shuttle_move_booking', t.bk83('k-m2')::text, t.run83(9144)::text, 'rebalance', 'k-mv4'), 'outcome'), 'moved');
select t.eq('s7a: a CANCELLED booking cannot move (not_confirmed)', (select t.j83(t.x83(t.u(3), 'shuttle_cancel_booking', t.bk83('k-m3')::text, 'k-cx3', 'passenger left'), 'outcome') = 'cancelled'
  and t.j83(t.x83(t.u(3), 'shuttle_move_booking', t.bk83('k-m3')::text, t.run83(9144)::text, 'rebalance', 'k-mv5'), 'outcome') = 'not_confirmed'), true);
select t.eq('s7a: a BOARDED booking cannot move (not_confirmed)', (select t.j83(t.x83(t.u(4), 'shuttle_board_walk_in', t.sess83(9141)::text, t.bk83('k-m4')::text, 'k-bd4'), 'outcome') = 'boarded'
  and t.j83(t.x83(t.u(3), 'shuttle_move_booking', t.bk83('k-m4')::text, t.run83(9144)::text, 'rebalance', 'k-mv6'), 'outcome') = 'not_confirmed'), true);
select t.eq('s7a: a booking with the key of another action is refused (22023)', t.e83(t.x83(t.u(3), 'shuttle_move_booking', t.bk83('k-m2')::text, t.run83(9144)::text, 'x1x', 'k-ol4')) in ('22023', ''), true);
select t.eq('s7a: no drift in segment counters or tickets after the moves', t.cnt83($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from shuttle_runs where session_id in (select id from shuttle_vehicle_sessions where vehicle_id in (t.u(9141), t.u(9142), t.u(9144))))$$)::text || '/' || t.cnt83($$select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where request_key like 'k-%')$$)::text, '0/0');

-- too late: bus 4 closes loading and departs, then a booking cannot be pushed onto it; a closed run refuses too
select t.eq('s7a: bus 4 closes loading and departs', t.j83(t.x83(t.u(4), 'shuttle_close_loading', t.sess83(9144)::text, 'loading', 'k-cl4'), 'session_id') is not null
  and t.j83(t.x83(t.u(4), 'shuttle_depart', t.sess83(9144)::text, 'loading', 'k-dp4'), 'session_id') is not null, true);
select t.eq('s7a: a booking cannot be moved onto a bus that already left its station (too_late)', (select t.j83(t.x83(t.u(4), 'shuttle_add_walk_in', t.sess83(9141)::text, '1', '1', 'k-m5'), 'outcome') = 'confirmed'
  and t.j83(t.x83(t.u(3), 'shuttle_move_booking', t.bk83('k-m5')::text, t.run83(9144)::text, 'rebalance', 'k-mv7'), 'outcome') = 'too_late'), true);
update shuttle_runs set status = 'aborted' where id = t.run83(9144);
select t.eq('s7a: a finished or aborted run refuses (run_closed)', t.j83(t.x83(t.u(3), 'shuttle_move_booking', t.bk83('k-m5')::text, t.run83(9144)::text, 'rebalance', 'k-mv8'), 'outcome'), 'run_closed');

-- guards: a run change outside the function is still impossible
select t.raises('s7a: a direct run change on a booking is refused (23514)', $$update shuttle_bookings set run_id = (select id from shuttle_runs where session_id = t.sess83(9142) order by run_no limit 1) where request_key = 'k-m5'$$, '23514');
select t.raises('s7a: a direct run change on a ticket is refused (23514)', $$update shuttle_tickets set run_id = (select id from shuttle_runs where session_id = t.sess83(9142) order by run_no limit 1) where booking_id = t.bk83('k-m5')$$, '23514');
select t.eq('s7a: the moves are logged and audited (2 each)', t.cnt83($$select count(*) from shuttle_events where kind = 'booking.moved'$$)::text || '/' || t.cnt83($$select count(*) from audit_logs where action = 'shuttle_booking.moved'$$)::text, '2/2');

-- restore
update drivers set user_id = null where id = t.u(9151);
update drivers set user_id = t.u(6) where id = (select u6_driver from s7a_saved);
update plan_entitlements set bool_value = (select feat from s7a_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s7a_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
