-- 85: Continuous Shuttle S7c (migration 0091): emergency halt in transit + resume on a replacement bus. Harness style (see 84). NOT RUN yet.
-- Users: u(3) manager (config, assign, operate, confirm), u(4) operations (assign, operate, NOT config), u(5) booking staff, u(6) driver of bus 9541, u(7) ownerB.
-- Fixtures 95xx: route 9501 (A B C), service 9521, buses 9541 (cap 4, first bus), 9542 (cap 4 spare), 9543 (cap 2), 9544 inactive, 9546 (cap 4, second live bus); drivers 9551 (u6), 9552.
select t.as_admin();
delete from t.results where name like 's7c: %';
create temp table s7c_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.x85(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j85(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.e85(x text) returns text language sql immutable as $$ select split_part(x, '|', 2) $$;
create or replace function t.sess85(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.run85() returns uuid language sql security definer as $$
  select r.id from public.shuttle_runs r join public.shuttle_operating_days d on d.id = r.day_id where d.service_id = t.u(9521) and d.status <> 'cancelled' order by r.run_no limit 1 $$;
create or replace function t.bk85(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.seg85(col text) returns text language plpgsql security definer as $$ declare r text; begin
  execute format('select string_agg(%I::text, '','' order by seg_idx) from public.shuttle_run_segments where run_id = %L', col, t.run85()) into r; return r; end $$;
create or replace function t.cnt85(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
grant execute on function t.x85(uuid, text, text[]), t.j85(text, text), t.e85(text), t.sess85(int), t.run85(), t.bk85(text), t.seg85(text), t.cnt85(text) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9501), t.u(101), 'S7c route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9511), t.u(101), t.u(9501), 'S7c A', 1, 'both'), (t.u(9512), t.u(101), t.u(9501), 'S7c B', 2, 'both'), (t.u(9513), t.u(101), t.u(9501), 'S7c C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(9521), t.u(101), t.u(9501), 'S7c Shuttle', 'forward', true, t.u(9511), true);
insert into buses (id, company_id, plate_number, capacity, status) values
  (t.u(9541), t.u(101), 'S7C-1', 4, 'active'), (t.u(9542), t.u(101), 'S7C-2', 4, 'active'), (t.u(9543), t.u(101), 'S7C-3', 2, 'active'),
  (t.u(9544), t.u(101), 'S7C-4', 4, 'inactive'), (t.u(9546), t.u(101), 'S7C-6', 4, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(9551), t.u(101), t.u(6), 'S7c driver 1', '+201000095051', 'active'), (t.u(9552), t.u(101), null, 'S7c driver 2', '+201000095052', 'active');

select t.eq('s7c: the day starts (bus 1 and bus 6, both forward from A)', t.e85(t.x85(t.u(3), 'shuttle_start_day', t.u(9521)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(9541), 'driver_id', t.u(9551), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(9546), 'driver_id', t.u(9552), 'start_station_idx', 0, 'direction', 'forward'))::text, 's7c-start')), '');

-- ======================= A. HALT REFUSALS (bus 1 still ready) =======================
select t.eq('s7c: operations (no config) cannot halt (P0002)', t.e85(t.x85(t.u(4), 'shuttle_emergency_halt', t.sess85(9541)::text, 'bus on fire', 'h0')), 'P0002');
select t.eq('s7c: booking staff cannot halt (P0002)', t.e85(t.x85(t.u(5), 'shuttle_emergency_halt', t.sess85(9541)::text, 'bus on fire', 'h0')), 'P0002');
select t.eq('s7c: company B owner cannot halt (P0002)', t.e85(t.x85(t.u(7), 'shuttle_emergency_halt', t.sess85(9541)::text, 'bus on fire', 'h0')), 'P0002');
select t.eq('s7c: the driver cannot halt his own bus (P0002)', t.e85(t.x85(t.u(6), 'shuttle_emergency_halt', t.sess85(9541)::text, 'bus on fire', 'h0')), 'P0002');
select t.eq('s7c: anon is refused (42501)', t.e85(t.x85(null, 'shuttle_emergency_halt', t.sess85(9541)::text, 'bus on fire', 'h0')), '42501');
select t.eq('s7c: a short reason is refused (22023)', t.e85(t.x85(t.u(3), 'shuttle_emergency_halt', t.sess85(9541)::text, 'x', 'h0')), '22023');
select t.eq('s7c: a bus that is not in transit answers not_in_transit with its state, nothing written', t.j85(t.x85(t.u(3), 'shuttle_emergency_halt', t.sess85(9541)::text, 'bus on fire', 'h0'), 'outcome')
  || '/' || (select state from shuttle_vehicle_sessions where id = t.sess85(9541)) || '/' || t.cnt85($$select count(*) from shuttle_events where kind = 'session.halted'$$)::text, 'not_in_transit/ready/0');

-- ======================= B. FULL BUS ON THE ROAD =======================
select t.eq('s7c: bus 1 opens loading', t.j85(t.x85(t.u(6), 'shuttle_open_loading', t.sess85(9541)::text, 'ready', 'c7-ol'), 'state'), 'loading');
select t.eq('s7c: walk-ins w1 (A>C x2), w2 (A>B x1), w3 (A>C x1)', t.j85(t.x85(t.u(4), 'shuttle_add_walk_in', t.sess85(9541)::text, '2', '2', 'c7-w1'), 'outcome') || t.j85(t.x85(t.u(4), 'shuttle_add_walk_in', t.sess85(9541)::text, '1', '1', 'c7-w2'), 'outcome')
  || t.j85(t.x85(t.u(4), 'shuttle_add_walk_in', t.sess85(9541)::text, '2', '1', 'c7-w3'), 'outcome'), 'confirmedconfirmedconfirmed');
select t.eq('s7c: all three board (4 seats aboard)', t.j85(t.x85(t.u(4), 'shuttle_board_walk_in', t.sess85(9541)::text, t.bk85('c7-w1')::text, 'c7-b1'), 'outcome') || t.j85(t.x85(t.u(4), 'shuttle_board_walk_in', t.sess85(9541)::text, t.bk85('c7-w2')::text, 'c7-b2'), 'outcome')
  || t.j85(t.x85(t.u(4), 'shuttle_board_walk_in', t.sess85(9541)::text, t.bk85('c7-w3')::text, 'c7-b3'), 'outcome'), 'boardedboardedboarded');
select t.eq('s7c: it departs with 4 aboard; counters 4,3', t.j85(t.x85(t.u(6), 'shuttle_depart', t.sess85(9541)::text, 'loading', 'c7-dep'), 'onboard') || '/' || t.seg85('confirmed_seats'), '4/4,3');

select t.eq('s7c: manager halts it in transit: halted, 4 aboard, leg A>B', (select t.j85(r, 'outcome') || '/' || t.j85(r, 'aboard') || '/' || t.j85(r, 'from_pos') || t.j85(r, 'to_pos')
  from (select t.x85(t.u(3), 'shuttle_emergency_halt', t.sess85(9541)::text, 'engine fire on the road', 'h1') r) x), 'halted/4/01');
select t.eq('s7c: leg interrupted without arrival, session out_of_service + halted', (select l.status || '/' || (l.arrived_at is null)::text from shuttle_legs l where l.session_id = t.sess85(9541))
  || '/' || (select state || '/' || out_of_service_from from shuttle_vehicle_sessions where id = t.sess85(9541)), 'interrupted/true/out_of_service/halted');
select t.eq('s7c: nothing else moved (counters 4,3, 4 boardings, 4 tickets boarded)', t.seg85('confirmed_seats') || '/' || t.cnt85($$select count(*) from shuttle_boardings where run_id = t.run85()$$)::text
  || '/' || t.cnt85($$select count(*) from shuttle_tickets where run_id = t.run85() and status = 'boarded'$$)::text, '4,3/4/4');
select t.eq('s7c: the same key replays', t.j85(t.x85(t.u(3), 'shuttle_emergency_halt', t.sess85(9541)::text, 'engine fire on the road', 'h1'), 'replayed'), 'true');
select t.eq('s7c: another key answers already_halted', t.j85(t.x85(t.u(3), 'shuttle_emergency_halt', t.sess85(9541)::text, 'again', 'h2'), 'outcome'), 'already_halted');
select t.eq('s7c: halted + audited once', t.cnt85($$select count(*) from shuttle_events where kind = 'session.halted'$$)::text || '/' || t.cnt85($$select count(*) from audit_logs where action = 'shuttle_session.emergency_halt'$$)::text, '1/1');
select t.eq('s7c: the halted bus cannot arrive (P0001 stale state)', t.e85(t.x85(t.u(6), 'shuttle_arrive', t.sess85(9541)::text, 'in_transit', 'c7-arr-h')), 'P0001');
select t.eq('s7c: it cannot return to service (23514)', t.e85(t.x85(t.u(3), 'shuttle_return_to_service', t.sess85(9541)::text, 'out_of_service', 'c7-ret-h')), '23514');
select t.eq('s7c: it cannot be ended (23514)', t.e85(t.x85(t.u(3), 'shuttle_end_session', t.sess85(9541)::text, 'out_of_service', 'c7-end-h')), '23514');
select t.eq('s7c: the station swap of 0090 refuses it (23514)', t.e85(t.x85(t.u(3), 'shuttle_replace_vehicle', t.sess85(9541)::text, t.u(9542)::text, 'wrong tool', 'c7-sw-h')), '23514');
select t.raises('s7c: a live session cannot be marked halted by hand (23514)', $$update shuttle_vehicle_sessions set out_of_service_from = 'halted' where vehicle_id = t.u(9546)$$, '23514');
select t.raises('s7c: a halted session cannot change state by hand (23514)', $$update shuttle_vehicle_sessions set state = 'arrived', out_of_service_from = null where vehicle_id = t.u(9541)$$, '23514');

-- ======================= C. RESUME REFUSALS =======================
select t.eq('s7c: operations cannot resume (P0002)', t.e85(t.x85(t.u(4), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9542)::text, 'spare bus sent', 'r0')), 'P0002');
select t.eq('s7c: a live bus session is not halted (23514)', t.e85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9546)::text, t.u(9542)::text, 'spare bus sent', 'r0')), '23514');
select t.eq('s7c: inactive bus refused (23514)', t.e85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9544)::text, 'spare bus sent', 'r0')), '23514');
select t.eq('s7c: the broken bus itself refused (22023)', t.e85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9541)::text, 'spare bus sent', 'r0')), '22023');
select t.eq('s7c: a bus in another live session refused (23505)', t.e85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9546)::text, 'spare bus sent', 'r0')), '23505');
select t.eq('s7c: unknown bus refused (P0002)', t.e85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9999)::text, 'spare bus sent', 'r0')), 'P0002');
select t.eq('s7c: bus 3 (2 seats) is too small: no_capacity, segments 0 and 1, 3 bookings listed', (select t.j85(r, 'outcome') || '/' || (r::jsonb -> 'overloaded_segments')::text || '/' || jsonb_array_length(r::jsonb -> 'overloaded_bookings')::text
  from (select t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9543)::text, 'smaller spare', 'r-small') r) x), 'no_capacity/[0, 1]/3');
select t.eq('s7c: the refusal changed NOTHING (still halted, no new session, one leg, counters + capacities)', (select state from shuttle_vehicle_sessions where id = t.sess85(9541))
  || '/' || t.cnt85($$select count(*) from shuttle_vehicle_sessions where vehicle_id = t.u(9543)$$)::text || '/' || t.cnt85($$select count(*) from shuttle_legs where run_id = t.run85()$$)::text
  || '/' || t.seg85('confirmed_seats') || '/' || t.seg85('capacity') || '/' || t.cnt85($$select count(*) from shuttle_events where idempotency_key = 'r-small'$$)::text, 'out_of_service/0/1/4,3/4,4/0');

-- ======================= D. RESUME =======================
select t.eq('s7c: manager resumes on bus 2: replaced, in_transit, 4 affected bookings are 3', (select t.j85(r, 'outcome') || '/' || t.j85(r, 'state') || '/' || t.j85(r, 'affected_bookings')
  from (select t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9542)::text, 'spare bus sent', 'r1') r) x), 'replaced/in_transit/3');
select t.eq('s7c: old session completed, points at its successor, no run', (select state || '/' || (replaced_by_session_id = t.sess85(9542))::text || '/' || coalesce(current_run_id::text, 'null') from shuttle_vehicle_sessions where id = t.sess85(9541)), 'completed/true/null');
select t.eq('s7c: new session: same driver, station A, 4 seats, carries the run, in_transit', (select (current_driver_id = t.u(9551))::text || '/' || station_idx::text || '/' || capacity::text || '/' || (current_run_id = t.run85())::text || '/' || state
  from shuttle_vehicle_sessions where id = t.sess85(9542)), 'true/0/4/true/in_transit');
select t.eq('s7c: the run points at the new session', (select session_id = t.sess85(9542) from shuttle_runs where id = t.run85()), true);
select t.eq('s7c: continuation leg: same hop, new bus, seq 1, points at the interrupted leg, 4 aboard copied', (select (l.vehicle_id = t.u(9542))::text || '/' || l.seq || '/' || l.from_station_idx || l.to_station_idx || '/' || l.status || '/' || (l.continuation_of_leg_id = o.id)::text || '/' || l.onboard_at_departure
  from shuttle_legs l join shuttle_legs o on o.session_id = t.sess85(9541) where l.session_id = t.sess85(9542)), 'true/1/01/in_transit/true/4');
select t.eq('s7c: history: the interrupted leg still names bus 1', (select (vehicle_id = t.u(9541))::text || '/' || status from shuttle_legs where session_id = t.sess85(9541)), 'true/interrupted');
select t.eq('s7c: assignments: old closed, new open on bus 2 with the same driver', t.cnt85($$select count(*) from shuttle_assignments where session_id = t.sess85(9541) and effective_to is not null$$)::text
  || '/' || t.cnt85($$select count(*) from shuttle_assignments where session_id = t.sess85(9542) and effective_to is null and vehicle_id = t.u(9542) and driver_id = t.u(9551)$$)::text, '1/1');
select t.eq('s7c: counters untouched, capacities rewritten from the station on (4,3 / 4,4)', t.seg85('confirmed_seats') || '/' || t.seg85('capacity'), '4,3/4,4');
select t.eq('s7c: tickets still valid for their run: 4 boarded, same run', t.cnt85($$select count(*) from shuttle_tickets where run_id = t.run85() and status = 'boarded'$$)::text, '4');
select t.eq('s7c: the same key replays, nothing created twice', t.j85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9542)::text, 'spare bus sent', 'r1'), 'replayed')
  || '/' || t.cnt85($$select count(*) from shuttle_vehicle_sessions where vehicle_id = t.u(9542)$$)::text, 'true/1');
select t.eq('s7c: another key on the finished session answers already_replaced', t.j85(t.x85(t.u(3), 'shuttle_resume_after_halt', t.sess85(9541)::text, t.u(9543)::text, 'again', 'r2'), 'outcome'), 'already_replaced');
select t.eq('s7c: logged once (halt, resume, took over) and audited (2)', t.cnt85($$select count(*) from shuttle_events where kind in ('session.halted', 'session.resumed_after_halt', 'session.vehicle_took_over') and session_id in (t.sess85(9541), t.sess85(9542))$$)::text
  || '/' || t.cnt85($$select count(*) from audit_logs where action in ('shuttle_session.emergency_halt', 'shuttle_session.resumed_after_halt') and entity_id = t.sess85(9541)$$)::text, '3/2');
select t.eq('s7c: the OLD session is closed to its driver, and the same driver arrives on the NEW one', t.e85(t.x85(t.u(6), 'shuttle_arrive', t.sess85(9541)::text, 'in_transit', 'c7-arr-old')) || '/'
  || t.j85(t.x85(t.u(6), 'shuttle_arrive', t.sess85(9542)::text, 'in_transit', 'c7-arr-new'), 'state'), 'P0002/arrived');
select t.eq('s7c: the passengers due at B alight through the new session (w2)', t.j85(t.x85(t.u(6), 'shuttle_alight', t.sess85(9542)::text, null, 'c7-al'), 'alighted'), '1');
select t.eq('s7c: no drift in counters or tickets', t.cnt85($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id = t.run85()$$)::text
  || '/' || t.cnt85($$select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where request_key like 'c7-w%')$$)::text, '0/0');

-- restore
update drivers set user_id = null where id = t.u(9551);
update drivers set user_id = t.u(6) where id = (select u6_driver from s7c_saved);
update plan_entitlements set bool_value = (select feat from s7c_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s7c_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
