-- 84: Continuous Shuttle S7b (migration 0090): replace the BUS of a live session at a station. Harness style.
-- Users: u(3) manager (assign+confirm+operate), u(4) operations (assign, operate, NOT confirm), u(5) booking staff (NOT assign), u(6) driver of bus 9341, u(7) ownerB.
-- Own fixtures (ids 93xx): route 9301 (A B C), service 9321, buses 9341 (cap 4, first bus of the day), 9342 (cap 4), 9343 (cap 2), 9344 (cap 6), 9345 inactive,
-- 9346 (scheduled trip in the next minutes), 9347 (cap 4, second live bus of the day); drivers 9351 (user u6, bus 9341), 9352 (bus 9347), 9358 (trip driver).
select t.as_admin();
delete from t.results where name like 's7b: %';
create temp table s7b_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.x84(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j84(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.e84(x text) returns text language sql immutable as $$ select split_part(x, '|', 2) $$;
create or replace function t.sess84(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.run84() returns uuid language sql security definer as $$
  select r.id from public.shuttle_runs r join public.shuttle_operating_days d on d.id = r.day_id where d.service_id = t.u(9321) and d.status <> 'cancelled' order by r.run_no limit 1 $$;
create or replace function t.bk84(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.seg84(col text) returns text language plpgsql security definer as $$ declare r text; begin
  execute format('select string_agg(%I::text, '','' order by seg_idx) from public.shuttle_run_segments where run_id = %L', col, t.run84()) into r; return r; end $$;
create or replace function t.cnt84(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
grant execute on function t.x84(uuid, text, text[]), t.j84(text, text), t.e84(text), t.sess84(int), t.run84(), t.bk84(text), t.seg84(text), t.cnt84(text) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9301), t.u(101), 'S7b route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9311), t.u(101), t.u(9301), 'S7b A', 1, 'both'), (t.u(9312), t.u(101), t.u(9301), 'S7b B', 2, 'both'), (t.u(9313), t.u(101), t.u(9301), 'S7b C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(9321), t.u(101), t.u(9301), 'S7b Shuttle', 'forward', true, t.u(9311), true);
insert into buses (id, company_id, plate_number, capacity, status) values
  (t.u(9341), t.u(101), 'S7B-1', 4, 'active'), (t.u(9342), t.u(101), 'S7B-2', 4, 'active'), (t.u(9343), t.u(101), 'S7B-3', 2, 'active'), (t.u(9344), t.u(101), 'S7B-4', 6, 'active'),
  (t.u(9345), t.u(101), 'S7B-5', 4, 'inactive'), (t.u(9346), t.u(101), 'S7B-6', 4, 'active'), (t.u(9347), t.u(101), 'S7B-7', 4, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(9351), t.u(101), t.u(6), 'S7b driver 1', '+201000093051', 'active'), (t.u(9352), t.u(101), null, 'S7b driver 2', '+201000093052', 'active'),
  (t.u(9358), t.u(101), null, 'S7b trip driver', '+201000093058', 'active');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
select t.u(9361), t.u(101), t.u(201), t.u(9346), t.u(9358), now() + interval '5 minutes', now() + interval '25 minutes', 50, 4, 'scheduled';

select t.eq('s7b: the day starts (two buses, both forward from A)', t.e84(t.x84(t.u(3), 'shuttle_start_day', t.u(9321)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(9341), 'driver_id', t.u(9351), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(9347), 'driver_id', t.u(9352), 'start_station_idx', 0, 'direction', 'forward'))::text, 's7b-start')), '');

-- ======================= A. REFUSALS =======================
select t.eq('s7b: booking staff (no assign) cannot swap (P0002)', t.e84(t.x84(t.u(5), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'broke down', 'k1')), 'P0002');
select t.eq('s7b: company B owner cannot swap (P0002)', t.e84(t.x84(t.u(7), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'broke down', 'k1')), 'P0002');
select t.eq('s7b: the driver cannot swap his own bus (P0002)', t.e84(t.x84(t.u(6), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'broke down', 'k1')), 'P0002');
select t.eq('s7b: anon is refused (42501)', t.e84(t.x84(null, 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'broke down', 'k1')), '42501');
select t.eq('s7b: a short reason is refused (22023)', t.e84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'x', 'k1')), '22023');
select t.eq('s7b: an inactive bus is refused (23514)', t.e84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9345)::text, 'broke down', 'k1')), '23514');
select t.eq('s7b: the same bus is refused (22023)', t.e84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9341)::text, 'broke down', 'k1')), '22023');
select t.eq('s7b: a bus in another live session is refused (23505)', t.e84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9347)::text, 'broke down', 'k1')), '23505');
select t.eq('s7b: a bus with a scheduled trip in the window is refused (23514)', t.e84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9346)::text, 'broke down', 'k1')), '23514');
select t.eq('s7b: an unknown bus is refused (P0002)', t.e84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9999)::text, 'broke down', 'k1')), 'P0002');
select t.eq('s7b: an out-of-service bus session cannot be swapped (23514)', (select t.j84(t.x84(t.u(3), 'shuttle_set_out_of_service', t.sess84(9347)::text, 'ready', 'k-oos', 'flat tyre'), 'state') = 'out_of_service'
  and t.e84(t.x84(t.u(3), 'shuttle_replace_vehicle', t.sess84(9347)::text, t.u(9341)::text, 'flat tyre', 'k-oos-sw')) = '23514'
  and t.j84(t.x84(t.u(3), 'shuttle_return_to_service', t.sess84(9347)::text, 'out_of_service', 'k-oos-back'), 'state') = 'ready'), true);
select t.eq('s7b: nothing changed so far (bus 1 session alone, ready)', t.cnt84($$select count(*) from shuttle_vehicle_sessions where vehicle_id = t.u(9341)$$)::text
  || '/' || (select state from shuttle_vehicle_sessions where id = t.sess84(9341)), '1/ready');

-- ======================= B. SWAP WHILE READY =======================
select t.eq('s7b: operations swaps bus 1 for bus 2 while ready: replaced, state ready', (select t.j84(r, 'outcome') || '/' || t.j84(r, 'state') from (select t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'engine failure', 'k-sw1') r) x), 'replaced/ready');
select t.eq('s7b: old session completed and points at its successor', (select state || '/' || (replaced_by_session_id = t.sess84(9342))::text || '/' || coalesce(current_run_id::text, 'null') from shuttle_vehicle_sessions where id = t.sess84(9341)), 'completed/true/null');
select t.eq('s7b: new session: same driver, same station, capacity of the new bus, carries the run', (select (current_driver_id = t.u(9351))::text || '/' || station_idx::text || '/' || capacity::text || '/' || (current_run_id = t.run84())::text
  from shuttle_vehicle_sessions where id = t.sess84(9342)), 'true/0/4/true');
select t.eq('s7b: the run points at the new session', (select session_id = t.sess84(9342) from shuttle_runs where id = t.run84()), true);
select t.eq('s7b: assignments: old one closed, new one open on the new bus with the same driver', t.cnt84($$select count(*) from shuttle_assignments where session_id = t.sess84(9341) and effective_to is not null$$)::text
  || '/' || t.cnt84($$select count(*) from shuttle_assignments where session_id = t.sess84(9342) and effective_to is null and vehicle_id = t.u(9342) and driver_id = t.u(9351)$$)::text, '1/1');
select t.eq('s7b: a ready swap creates no visit yet', t.cnt84($$select count(*) from shuttle_station_visits where session_id = t.sess84(9342)$$)::text, '0');
select t.eq('s7b: the same key replays, nothing is created twice', t.j84(t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9342)::text, 'engine failure', 'k-sw1'), 'replayed')
  || '/' || t.cnt84($$select count(*) from shuttle_vehicle_sessions where vehicle_id = t.u(9342)$$)::text, 'true/1');
select t.eq('s7b: another key on the finished session answers already_replaced with the successor', (select t.j84(r, 'outcome') || '/' || (t.j84(r, 'new_session_id') = t.sess84(9342)::text)::text
  from (select t.x84(t.u(4), 'shuttle_replace_vehicle', t.sess84(9341)::text, t.u(9343)::text, 'again', 'k-sw1b') r) x), 'already_replaced/true');
select t.eq('s7b: swapped, logged and audited once (two events: out and in)', t.cnt84($$select count(*) from shuttle_events where kind = 'session.vehicle_replaced'$$)::text
  || '/' || t.cnt84($$select count(*) from shuttle_events where kind = 'session.vehicle_took_over'$$)::text || '/' || t.cnt84($$select count(*) from audit_logs where action = 'shuttle_session.vehicle_replaced'$$)::text, '1/1/1');
select t.eq('s7b: the OLD session is closed to its driver (P0002)', t.e84(t.x84(t.u(6), 'shuttle_open_loading', t.sess84(9341)::text, 'ready', 'k-ol-old')), 'P0002');
select t.eq('s7b: the same driver (user u6) opens loading on the NEW session at once', t.j84(t.x84(t.u(6), 'shuttle_open_loading', t.sess84(9342)::text, 'ready', 'k-ol-new'), 'state'), 'loading');

-- ======================= C. SWAP WHILE LOADING, with passengers =======================
select t.eq('s7b: walk-ins w1 (A>B x1), w2 (A>C x2), w3 (A>C x1)', t.j84(t.x84(t.u(4), 'shuttle_add_walk_in', t.sess84(9342)::text, '1', '1', 'k-w1'), 'outcome') || t.j84(t.x84(t.u(4), 'shuttle_add_walk_in', t.sess84(9342)::text, '2', '2', 'k-w2'), 'outcome')
  || t.j84(t.x84(t.u(4), 'shuttle_add_walk_in', t.sess84(9342)::text, '2', '1', 'k-w3'), 'outcome'), 'confirmedconfirmedconfirmed');
select t.eq('s7b: counters 4,3 (bus full on segment 0)', t.seg84('confirmed_seats'), '4,3');
select t.eq('s7b: w2 boards both seats', t.j84(t.x84(t.u(4), 'shuttle_board_walk_in', t.sess84(9342)::text, t.bk84('k-w2')::text, 'k-bw2'), 'outcome'), 'boarded');
select t.eq('s7b: bus 3 (2 seats) is too small: no_capacity, segments 0 and 1 listed, 3 bookings listed', (select t.j84(r, 'outcome') || '/' || (r::jsonb -> 'overloaded_segments')::text || '/' || jsonb_array_length(r::jsonb -> 'overloaded_bookings')::text
  from (select t.x84(t.u(3), 'shuttle_replace_vehicle', t.sess84(9342)::text, t.u(9343)::text, 'smaller bus', 'k-sw-small') r) x), 'no_capacity/[0, 1]/3');
select t.eq('s7b: the refusal changed NOTHING (same session live, no new session, counters, capacities)', t.cnt84($$select count(*) from shuttle_vehicle_sessions where vehicle_id = t.u(9343)$$)::text
  || '/' || (select state from shuttle_vehicle_sessions where id = t.sess84(9342)) || '/' || t.seg84('confirmed_seats') || '/' || t.seg84('capacity'), '0/loading/4,3/4,4');
select t.eq('s7b: a refused swap leaves no event and no audit row', t.cnt84($$select count(*) from shuttle_events where idempotency_key = 'k-sw-small'$$)::text || '/' || t.cnt84($$select count(*) from audit_logs where action = 'shuttle_session.vehicle_replaced'$$)::text, '0/1');

select t.eq('s7b: manager swaps to bus 4 (6 seats) while loading: replaced, state loading', (select t.j84(r, 'outcome') || '/' || t.j84(r, 'state') || '/' || t.j84(r, 'affected_bookings')
  from (select t.x84(t.u(3), 'shuttle_replace_vehicle', t.sess84(9342)::text, t.u(9344)::text, 'bigger bus', 'k-sw2') r) x), 'replaced/loading/3');
select t.eq('s7b: counters untouched, capacities rewritten from the station on', t.seg84('confirmed_seats') || '/' || t.seg84('capacity'), '4,3/6,6');
select t.eq('s7b: the new session has its own visit at A, loading re-opened', t.cnt84($$select count(*) from shuttle_station_visits where session_id = t.sess84(9344) and station_idx = 0 and loading_started_at is not null and loading_closed_at is null$$)::text, '1');
select t.eq('s7b: the boarded passengers kept their old session id and are aboard on the NEW manifest', t.cnt84($$select count(*) from shuttle_boardings where booking_id = t.bk84('k-w2') and session_id <> t.sess84(9344)$$)::text
  || '/' || t.j84(t.x84(t.u(3), 'shuttle_driver_manifest', t.sess84(9344)::text), 'aboard_count'), '2/2');
select t.eq('s7b: bookings and tickets did not move: w2 boarded, w3 ticket valid on the same run', (select status from shuttle_bookings where request_key = 'k-w2') || '/'
  || t.cnt84($$select count(*) from shuttle_tickets where booking_id = t.bk84('k-w3') and run_id = t.run84() and status = 'valid'$$)::text, 'boarded/1');
select t.eq('s7b: the new bus boards the rest (w3, w1)', t.j84(t.x84(t.u(4), 'shuttle_board_walk_in', t.sess84(9344)::text, t.bk84('k-w3')::text, 'k-bw3'), 'outcome')
  || t.j84(t.x84(t.u(4), 'shuttle_board_walk_in', t.sess84(9344)::text, t.bk84('k-w1')::text, 'k-bw1'), 'outcome'), 'boardedboarded');
select t.eq('s7b: loading closed on the big bus, then back to bus 2 (4 seats, the counters still fit): replaced', (select t.j84(t.x84(t.u(4), 'shuttle_close_loading', t.sess84(9344)::text, 'loading', 'k-cl2'), 'already_closed') = 'false'
  and t.j84(t.x84(t.u(3), 'shuttle_replace_vehicle', t.sess84(9344)::text, t.u(9342)::text, 'bus 2 repaired', 'k-sw3'), 'outcome') = 'replaced'), true);
select t.eq('s7b: bus 2 (new session) has loading re-opened and capacities back to 4,4', t.cnt84($$select count(*) from shuttle_station_visits where session_id = t.sess84(9342) and loading_closed_at is null and loading_started_at is not null$$)::text
  || '/' || t.seg84('capacity'), '1/4,4');
select t.eq('s7b: it departs; the head count is the 4 seats aboard', t.j84(t.x84(t.u(4), 'shuttle_depart', t.sess84(9342)::text, 'loading', 'k-dep1'), 'onboard'), '4');
select t.eq('s7b: the leg carries the CURRENT bus', (select (vehicle_id = t.u(9342))::text from shuttle_legs where session_id = t.sess84(9342)), 'true');
select t.eq('s7b: in transit a swap is refused (23514)', t.e84(t.x84(t.u(3), 'shuttle_replace_vehicle', t.sess84(9342)::text, t.u(9341)::text, 'on the road', 'k-sw-transit')), '23514');

-- ======================= D. SWAP WHILE ARRIVED =======================
select t.eq('s7b: bus 2 arrives at B', t.j84(t.x84(t.u(4), 'shuttle_arrive', t.sess84(9342)::text, 'in_transit', 'k-arr1'), 'state'), 'arrived');
select t.eq('s7b: w1 (boarded under an OLDER session) alights through the current session', (select t.j84(r, 'outcome') || '/' || t.j84(r, 'alighted') from (select t.x84(t.u(4), 'shuttle_alight', t.sess84(9342)::text, null, 'k-al1') r) x), 'alighted/1');
select t.eq('s7b: swap at B to the big bus: replaced, state arrived, station 1', (select t.j84(r, 'outcome') || '/' || t.j84(r, 'state') || '/' || t.j84(r, 'station_pos')
  from (select t.x84(t.u(3), 'shuttle_replace_vehicle', t.sess84(9342)::text, t.u(9344)::text, 'bus 2 broke again', 'k-sw4') r) x), 'replaced/arrived/1');
select t.eq('s7b: capacities behind the bus stay, ahead are rewritten', t.seg84('capacity'), '4,6');
select t.eq('s7b: the new visit at B keeps the real arrival time and has not started loading', t.cnt84($$select count(*) from shuttle_station_visits v join shuttle_station_visits o on o.run_id = v.run_id and o.station_idx = v.station_idx and o.session_id <> v.session_id
  where v.session_id = t.sess84(9344) and v.station_idx = 1 and v.arrived_at = o.arrived_at and v.loading_started_at is null$$)::text, '1');
select t.eq('s7b: three seats still aboard on the new manifest', t.j84(t.x84(t.u(3), 'shuttle_driver_manifest', t.sess84(9344)::text), 'aboard_count'), '3');
select t.eq('s7b: the session cannot END with passengers aboard that an older bus took (23514)', t.e84(t.x84(t.u(3), 'shuttle_end_session', t.sess84(9344)::text, 'arrived', 'k-end0')), '23514');
select t.eq('s7b: a boarding of an older session can be voided through the carrying session', (select t.j84(r, 'outcome') || '/' || t.j84(r, 'booking_ended_as') from (select t.x84(t.u(3), 'shuttle_void_boarding',
  (select id from shuttle_boardings where booking_id = t.bk84('k-w3'))::text, 'wrong passenger', 'k-void3') r) x), 'voided/no_show');
select t.eq('s7b: counters after alight + void: 2,2', t.seg84('confirmed_seats'), '2,2');
select t.eq('s7b: loading opens again at B (nobody due here is left aboard)', t.j84(t.x84(t.u(4), 'shuttle_open_loading', t.sess84(9344)::text, 'arrived', 'k-ol-b'), 'state'), 'loading');
select t.eq('s7b: departs B with the 2 seats of w2 aboard', t.j84(t.x84(t.u(4), 'shuttle_close_loading', t.sess84(9344)::text, 'loading', 'k-cl-b'), 'session_id') is not null
  and t.j84(t.x84(t.u(4), 'shuttle_depart', t.sess84(9344)::text, 'loading', 'k-dep2'), 'onboard') = '2', true);
select t.eq('s7b: arrives at C, the last station', t.j84(t.x84(t.u(4), 'shuttle_arrive', t.sess84(9344)::text, 'in_transit', 'k-arr2'), 'state'), 'arrived');
select t.eq('s7b: w2 alights at C and is completed', (select t.j84(r, 'alighted') || '/' || t.j84(r, 'completed_bookings') from (select t.x84(t.u(4), 'shuttle_alight', t.sess84(9344)::text, null, 'k-al2') r) x), '2/1');
select t.eq('s7b: with nobody aboard the session ends', t.j84(t.x84(t.u(3), 'shuttle_end_session', t.sess84(9344)::text, 'arrived', 'k-end1'), 'state'), 'completed');

-- ======================= E. HISTORY AND INVARIANTS =======================
select t.eq('s7b: past legs keep the bus that drove them', (select string_agg(right(vehicle_id::text, 4), ',' order by departed_at) from shuttle_legs where run_id = t.run84()), '9342,9344');
select t.eq('s7b: assignment history: 5 rows for the swaps and the end, only bus 7 (never swapped) still open', t.cnt84($$select count(*) from shuttle_assignments where session_id in (select id from shuttle_vehicle_sessions where day_id = (select day_id from shuttle_runs where id = t.run84()))$$)::text
  || '/' || t.cnt84($$select count(*) from shuttle_assignments where effective_to is null and session_id in (select id from shuttle_vehicle_sessions where day_id = (select day_id from shuttle_runs where id = t.run84()))$$)::text, '6/1');
select t.eq('s7b: four swaps logged and audited', t.cnt84($$select count(*) from shuttle_events where kind = 'session.vehicle_replaced'$$)::text || '/' || t.cnt84($$select count(*) from audit_logs where action = 'shuttle_session.vehicle_replaced'$$)::text, '4/4');
select t.eq('s7b: no drift in segment counters or tickets', t.cnt84($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id = t.run84()$$)::text
  || '/' || t.cnt84($$select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where request_key like 'k-w%')$$)::text, '0/0');
select t.raises('s7b: a replaced session cannot lose its successor (23514)', $$update shuttle_vehicle_sessions set replaced_by_session_id = null where id = (select id from shuttle_vehicle_sessions where vehicle_id = t.u(9341))$$, '23514');
select t.raises('s7b: a live session cannot be marked replaced (23514)', $$update shuttle_vehicle_sessions set replaced_by_session_id = (select id from shuttle_vehicle_sessions where vehicle_id = t.u(9341)) where vehicle_id = t.u(9347)$$, '23514');

-- restore
update drivers set user_id = null where id = t.u(9351);
update drivers set user_id = t.u(6) where id = (select u6_driver from s7b_saved);
update plan_entitlements set bool_value = (select feat from s7b_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s7b_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
