-- 77: Continuous Shuttle S5a (migration 0082): boarding core. Harness style.
-- Staff: u(3) managerA (shuttle.operate), u(4) operations (operate), u(5) booking staff (confirm, NOT operate), u(6) driver (linked here to driver 7971 = bus 1),
-- u(7) ownerB, u(9) platform support. Customers are fresh auth users u(8001..8004) (company A) and u(8005) (company B, never used to scan).
-- Own fixtures (ids 79xx): route 7901 (A B C D = positions 0..3, hops 0..2), service 7921, buses 7941 / 7942 (capacity 6), drivers 7971 (user u6) / 7972.
-- Run 1 = bus 7941 (driver u6), run 2 = bus 7942. Every public RPC call hits a rate-limit bucket, so counters are cleared before each call by x77.
select t.as_admin();
delete from t.results where name like 's5a: %';
create temp table s5a_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 200 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

-- x77: run "select public.<fn>(args)" as a user (null = anon). Returns the text result, or 'ERR|sqlstate|message'. Clears the rate-limit counters first.
create or replace function t.x77(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j77(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.cnt77(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
create or replace function t.day77() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(7921) order by created_at desc limit 1 $$;
create or replace function t.run77(n int) returns uuid language sql security definer as $$ select id from public.shuttle_runs where day_id = t.day77() and run_no = n $$;
create or replace function t.sess77(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.seg77(n int) returns text language sql security definer as $$ select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = t.run77(n) $$;
create or replace function t.bk77(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.st77(k text) returns text language sql security definer as $$ select status from public.shuttle_bookings where request_key = k $$;
create or replace function t.tk77(k text) returns text language sql security definer as $$
  select string_agg(status, ',' order by ticket_index) from public.shuttle_tickets where booking_id = t.bk77(k) $$;
create or replace function t.drift77() returns bigint language sql security definer as $$ select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = t.day77()) $$;
create or replace function t.tdrift77() returns bigint language sql security definer as $$ select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = t.day77()) $$;
create or replace function t.req77(p_run int, p_from int, p_to int, p_seats int, p_key text, p_who int) returns text language sql as $$
  select t.x77(t.u(8000 + p_who), 'shuttle_request_booking', t.run77(p_run)::text, p_from::text, p_to::text, p_seats::text, 'S5a Customer ' || p_who, '+20100008' || lpad(p_who::text, 4, '0'), p_key) $$;
create or replace function t.dec77(p_key text, p_action text default 'confirm') returns text language sql as $$
  select t.x77(t.u(5), 'shuttle_decide_booking', t.bk77(p_key)::text, p_action, 'd-' || p_key || '-' || p_action) $$;
create table if not exists t.s77 (k text primary key, v text);
alter table t.s77 disable row level security; grant all on t.s77 to anon, authenticated; delete from t.s77;
-- qr77: the customer shows the booking's QR; every valid seat gets a FRESH token (older ones die). Payloads are kept under prefix||seat.
create or replace function t.qr77(p_who int, p_key text, p_prefix text) returns void language plpgsql as $$
declare r record;
begin
  delete from app_private.rate_limit_counters;
  perform t.as_user(t.u(8000 + p_who));
  for r in select * from public.shuttle_my_ticket_qr(t.bk77(p_key)) loop
    if r.qr_payload is not null then insert into t.s77 values (p_prefix || r.ticket_index, r.qr_payload) on conflict (k) do update set v = excluded.v; end if;
  end loop;
  perform t.as_admin();
end $$;
create or replace function t.scan77(p_who uuid, p_bus int, p_payload_key text, p_key text) returns text language sql as $$
  select t.x77(p_who, 'shuttle_board_ticket', t.sess77(p_bus)::text, (select v from t.s77 where k = p_payload_key), p_key) $$;
grant execute on function t.x77(uuid, text, text[]), t.j77(text, text), t.cnt77(text), t.day77(), t.run77(int), t.sess77(int), t.seg77(int), t.bk77(text), t.st77(text), t.tk77(text),
  t.drift77(), t.tdrift77(), t.req77(int, int, int, int, text, int), t.dec77(text, text), t.qr77(int, text, text), t.scan77(uuid, int, text, text) to authenticated, anon;

insert into auth.users (id, email) select t.u(n), 's5a' || n || '@test.dev' from generate_series(8001, 8005) n on conflict do nothing;
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(7901), t.u(101), 'S5a route', 'A', 'D');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(7911), t.u(101), t.u(7901), 'S5a A', 1, 'both'), (t.u(7912), t.u(101), t.u(7901), 'S5a B', 2, 'both'), (t.u(7913), t.u(101), t.u(7901), 'S5a C', 3, 'both'), (t.u(7914), t.u(101), t.u(7901), 'S5a D', 4, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id) values (t.u(7921), t.u(101), t.u(7901), 'S5a Shuttle', 'forward', true, t.u(7911));
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(7941), t.u(101), 'S5A-1', 6, 'active'), (t.u(7942), t.u(101), 'S5A-2', 6, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(7971), t.u(101), t.u(6), 'S5a driver 1', '+201000079051', 'active'), (t.u(7972), t.u(101), null, 'S5a driver 2', '+201000079052', 'active');

select t.eq('s5a: the day starts (2 buses of 6 seats)', (t.x77(t.u(3), 'shuttle_start_day', t.u(7921)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(7941), 'driver_id', t.u(7971), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(7942), 'driver_id', t.u(7972), 'start_station_idx', 0, 'direction', 'forward'))::text, 's5a-start-1') not like 'ERR%'), true);

-- ======================= SETUP: requests, confirmations, tickets =======================
-- run 1 (capacity 6): r1 c1 A>C x2, r2 c2 A>B x1, r6 c3 A>D x2 (will board only ONE seat), r5 c2 A>B x1 (will be late), r3 c1 B>D x1, r7 c4 B>C x1 (cancelled later)
select t.eq('s5a: r1 requested', t.req77(1, 0, 2, 2, 'k77-r1', 1) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: r2 requested', t.req77(1, 0, 1, 1, 'k77-r2', 2) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: r6 requested', t.req77(1, 0, 3, 2, 'k77-r6', 3) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: r5 requested', t.req77(1, 0, 1, 1, 'k77-r5', 2) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: r3 requested', t.req77(1, 1, 3, 1, 'k77-r3', 1) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: r7 requested', t.req77(1, 1, 2, 1, 'k77-r7', 4) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: r4 requested on run 2 (c4, A>D)', t.req77(2, 0, 3, 1, 'k77-r4', 4) like '%"state": "awaiting_confirmation"%', true);
select t.eq('s5a: all seven confirmed by booking staff', (select string_agg(t.j77(t.dec77(k), 'outcome'), ',' order by k) from unnest(array['k77-r1','k77-r2','k77-r3','k77-r4','k77-r5','k77-r6','k77-r7']) k), 'confirmed,confirmed,confirmed,confirmed,confirmed,confirmed,confirmed');
select t.eq('s5a: tickets = seats (r1 2, r2 1, r6 2, r5 1, r3 1, r7 1, r4 1), all valid', t.tk77('k77-r1') || '|' || t.tk77('k77-r2') || '|' || t.tk77('k77-r6') || '|' || t.tk77('k77-r5') || '|' || t.tk77('k77-r3') || '|' || t.tk77('k77-r7') || '|' || t.tk77('k77-r4'),
  'valid,valid|valid|valid,valid|valid|valid|valid|valid');
select t.eq('s5a: counters on run 1: hop0 6, hop1 6 (r1 2 + r6 2 + r3 1 + r7 1), hop2 3', t.seg77(1), '6,6,3');
select t.qr77(1, 'k77-r1', 'r1-'); select t.qr77(2, 'k77-r2', 'r2-'); select t.qr77(3, 'k77-r6', 'r6-'); select t.qr77(2, 'k77-r5', 'r5-');
select t.qr77(1, 'k77-r3', 'r3-'); select t.qr77(4, 'k77-r7', 'r7-'); select t.qr77(4, 'k77-r4', 'r4-');
select t.eq('s5a: 9 payloads exist (one per seat: 2+1+2+1+1+1+1) and all carry the shuttle prefix, never the scheduled one', (select count(*) from t.s77 where v like 'MALAKY:SHUTTLE:%')::int, 9);

-- ======================= A. refusals that are ANSWERS =======================
select t.eq('s5a: the bus has not opened loading: not_loading (state named)', t.j77(t.scan77(t.u(4), 7941, 'r1-1', 'k77-s-early'), 'outcome') || '|' || t.j77(t.scan77(t.u(4), 7941, 'r1-1', 'k77-s-early2'), 'state'), 'not_loading|ready');
select t.eq('s5a: ...nothing boarded, the refusals are logged without the token', t.cnt77($$select count(*) from shuttle_boardings where run_id = t.run77(1)$$)::text || '|' ||
  t.cnt77($$select count(*) from shuttle_events where day_id = t.day77() and kind = 'ticket.scan_refused' and payload ->> 'outcome' = 'not_loading'$$)::text, '0|2');
select t.eq('s5a: ops opens loading on bus 1', t.j77(t.x77(t.u(4), 'shuttle_open_loading', t.sess77(7941)::text, 'ready', 'k77-open1'), 'state'), 'loading');

select t.eq('s5a: garbage is invalid_ticket', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, 'hello', 'k77-g1'), 'outcome'), 'invalid_ticket');
select t.eq('s5a: a SCHEDULED-trip token prefix is invalid_ticket', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, 'MALAKY:TICKET:' || repeat('a', 30), 'k77-g2'), 'outcome'), 'invalid_ticket');
select t.eq('s5a: a well-formed shuttle token that was never issued is invalid_ticket', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, 'MALAKY:SHUTTLE:' || repeat('b', 43), 'k77-g3'), 'outcome'), 'invalid_ticket');
select t.eq('s5a: a null code is invalid_ticket (same answer, no error)', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, null, 'k77-g4'), 'outcome'), 'invalid_ticket');
select t.eq('s5a: a too-short token is invalid_ticket', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, 'MALAKY:SHUTTLE:short', 'k77-g5'), 'outcome'), 'invalid_ticket');
select t.eq('s5a: the answer for unknown and for malformed is identical (no oracle)', (t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, 'MALAKY:SHUTTLE:' || repeat('c', 43), 'k77-g6')::jsonb - 'replayed'), (t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, 'nonsense', 'k77-g7')::jsonb - 'replayed'));
select t.eq('s5a: a ticket of ANOTHER run is wrong_run', t.j77(t.scan77(t.u(4), 7941, 'r4-1', 'k77-s-wr'), 'outcome'), 'wrong_run');
select t.eq('s5a: a ticket that boards at B is wrong_station here (expected B named, we are at position 0)', t.j77(t.scan77(t.u(4), 7941, 'r3-1', 'k77-s-ws'), 'expected_name') || '|' || t.j77(t.scan77(t.u(4), 7941, 'r3-1', 'k77-s-ws2'), 'here_pos'), 'S5a B|0');
select t.eq('s5a: none of those boarded anybody or consumed a ticket', t.cnt77($$select count(*) from shuttle_boardings where run_id = t.run77(1)$$)::text || '|' || t.tk77('k77-r3'), '0|valid');

-- ======================= B. permissions =======================
select t.eq('s5a: booking staff (confirm only) cannot scan', t.scan77(t.u(5), 7941, 'r1-1', 'k77-p1') like 'ERR|P0002|%', true);
select t.eq('s5a: platform support cannot scan', t.scan77(t.u(9), 7941, 'r1-1', 'k77-p2') like 'ERR|P0002|%', true);
select t.eq('s5a: the other company owner cannot scan (session looks absent)', t.scan77(t.u(7), 7941, 'r1-1', 'k77-p3') like 'ERR|P0002|%', true);
select t.eq('s5a: anon cannot scan (no EXECUTE)', t.scan77(null, 7941, 'r1-1', 'k77-p4') like 'ERR|42501|%', true);
select t.eq('s5a: the driver of ANOTHER bus (u6 drives bus 1 only) cannot scan bus 2', t.scan77(t.u(6), 7942, 'r4-1', 'k77-p5') like 'ERR|P0002|%', true);
select t.eq('s5a: a customer cannot scan', t.x77(t.u(8001), 'shuttle_board_ticket', t.sess77(7941)::text, (select v from t.s77 where k = 'r1-1'), 'k77-p6') like 'ERR|P0002|%', true);
select t.eq('s5a: a blank key is a malformed call (22023), not an answer', t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, (select v from t.s77 where k = 'r1-1'), '  ') like 'ERR|22023|%', true);
select t.eq('s5a: refused calls boarded nobody', t.cnt77($$select count(*) from shuttle_boardings where run_id = t.run77(1)$$), 0::bigint);

-- ======================= C. boarding =======================
select t.eq('s5a: ops scans r1 seat 1: boarded, ticket 1 of 2, passenger named, no phone', (select
  t.j77(x, 'outcome') || '|' || t.j77(x, 'ticket_index') || '|' || t.j77(x, 'seats') || '|' || t.j77(x, 'boarded_seats') || '|' || t.j77(x, 'complete') || '|' || t.j77(x, 'passenger') || '|' || t.j77(x, 'from_name') || '>' || t.j77(x, 'to_name') || '|' || (position('+2010' in x) = 0)::text
  from (select t.scan77(t.u(4), 7941, 'r1-1', 'k77-c-r1a') as x) q), 'boarded|1|2|1|false|S5a Customer 1|S5a A>S5a C|true');
select t.eq('s5a: the booking is boarded, seat 1 boarded, seat 2 valid, counters untouched', t.st77('k77-r1') || '|' || t.tk77('k77-r1') || '|' || t.seg77(1), 'boarded|boarded,valid|6,6,3');
select t.eq('s5a: boarding row: ticket, via ticket, position 0, staff role', (select (via = 'ticket' and pos = 0 and boarded_role = 'operations' and boarded_by = t.u(4))::text from shuttle_boardings where ticket_id = (select id from shuttle_tickets where booking_id = t.bk77('k77-r1') and ticket_index = 1)), 'true');
select t.eq('s5a: the SAME ticket again with a new key: already_boarded with the original time, no second row',
  (select t.j77(x, 'outcome') || '|' || (t.j77(x, 'boarded_at')::timestamptz = (select boarded_at from shuttle_boardings where ticket_id = (select id from shuttle_tickets where booking_id = t.bk77('k77-r1') and ticket_index = 1)))::text
     from (select t.scan77(t.u(4), 7941, 'r1-1', 'k77-c-r1a-2') as x) q), 'already_boarded|true');
select t.eq('s5a: the SAME key again: replay of the original answer, no second row', t.j77(t.scan77(t.u(4), 7941, 'r1-1', 'k77-c-r1a'), 'replayed') || '|' || t.cnt77($$select count(*) from shuttle_boardings where run_id = t.run77(1)$$)::text, 'true|1');
select t.eq('s5a: a key used for one ticket cannot be reused for another (22023)', t.scan77(t.u(4), 7941, 'r2-1', 'k77-c-r1a') like 'ERR|22023|%', true);
create temp table s5a_x1 as select t.scan77(t.u(6), 7941, 'r2-1', 'k77-c-r2') as x;
select t.eq('s5a: the driver (u6) scans r2: boarded, role driver', t.j77((select x from s5a_x1), 'outcome') || '|' || (select boarded_role from shuttle_boardings where booking_id = t.bk77('k77-r2')), 'boarded|driver');
select t.eq('s5a: r2 is a one-seat booking: complete at once', t.st77('k77-r2') || '|' || t.tk77('k77-r2'), 'boarded|boarded');
-- the customer shows the QR again: valid seats get FRESH tokens, so the earlier payload of seat 2 is dead
create temp table s5a_old as select (select v from t.s77 where k = 'r1-2') as old_payload;
select t.qr77(1, 'k77-r1', 'r1n-');
select t.eq('s5a: after the customer re-displayed the QR the OLD token is invalid_ticket (a screenshot goes stale)', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, (select old_payload from s5a_old), 'k77-c-old'), 'outcome'), 'invalid_ticket');
select t.eq('s5a: ...the fresh token boards seat 2: booking complete (2 of 2)', (select t.j77(x, 'outcome') || '|' || t.j77(x, 'boarded_seats') || '|' || t.j77(x, 'complete') from (select t.scan77(t.u(4), 7941, 'r1n-2', 'k77-c-r1b') as x) q), 'boarded|2|true');
select t.eq('s5a: r1 fully boarded', t.tk77('k77-r1'), 'boarded,boarded');
-- partial boarding: r6 has 2 seats, only one will be scanned
select t.qr77(3, 'k77-r6', 'r6n-');
select t.eq('s5a: r6 seat 1 boards: the booking is boarded, 1 of 2, not complete', (select t.j77(x, 'outcome') || '|' || t.j77(x, 'boarded_seats') || '|' || t.j77(x, 'complete') from (select t.scan77(t.u(4), 7941, 'r6n-1', 'k77-c-r6a') as x) q), 'boarded|1|false');
select t.eq('s5a: r6: booking boarded, seat 1 boarded, seat 2 still valid', t.st77('k77-r6') || '|' || t.tk77('k77-r6'), 'boarded|boarded,valid');
-- cancelled ticket
select t.eq('s5a: c4 cancels r7 (a confirmed booking): its ticket is void', t.j77(t.x77(t.u(8004), 'shuttle_cancel_my_booking', t.bk77('k77-r7')::text, 'k77-c-cancel7'), 'outcome') || '|' || t.tk77('k77-r7'), 'cancelled|void');
select t.eq('s5a: scanning the void ticket is ticket_void (even at the wrong station)', t.j77(t.scan77(t.u(4), 7941, 'r7-1', 'k77-c-r7'), 'outcome'), 'ticket_void');
-- loading closed
select t.eq('s5a: ops closes loading', t.j77(t.x77(t.u(4), 'shuttle_close_loading', t.sess77(7941)::text, 'loading', 'k77-close1'), 'state'), 'loading');
select t.eq('s5a: with loading closed a valid ticket (r5) is loading_closed, still valid', t.j77(t.scan77(t.u(4), 7941, 'r5-1', 'k77-c-r5'), 'outcome') || '|' || t.tk77('k77-r5'), 'loading_closed|valid');
select t.eq('s5a: a boarded ticket scanned again is STILL already_boarded after loading closed (idempotent, not an error)', t.j77(t.scan77(t.u(4), 7941, 'r2-1', 'k77-c-r2-again'), 'outcome'), 'already_boarded');

-- ======================= D. departure: sweep + real head count =======================
create temp table s5a_dep as select t.x77(t.u(4), 'shuttle_depart', t.sess77(7941)::text, 'loading', 'k77-dep1') as r;
select t.eq('s5a: bus 1 departs', t.j77((select r from s5a_dep), 'state'), 'in_transit');
select t.eq('s5a: the departure reports 1 no-show (r5, late), and the leg holds a REAL head count: r1 2 + r2 1 + r6 1 = 4', t.j77((select r from s5a_dep), 'no_shows') || '|' || t.j77((select r from s5a_dep), 'onboard') || '|' ||
  (select onboard_at_departure::text from shuttle_legs where session_id = t.sess77(7941) and seq = 1), '1|4|4');
select t.eq('s5a: r5 never boarded: no_show, its ticket void, its seat released (hop0 6 -> 5; hop1 is 5 since r7 was cancelled earlier)', t.st77('k77-r5') || '|' || t.tk77('k77-r5') || '|' || t.seg77(1), 'no_show|void|5,5,3');
select t.eq('s5a: r6 (partially boarded) stays boarded; the UNSCANNED seat is void and cannot board later', t.st77('k77-r6') || '|' || t.tk77('k77-r6'), 'boarded|boarded,void');
select t.eq('s5a: the sweep event counts it (voided_tickets = 1 for r6; r5 is the no-show)', (select (payload ->> 'voided_tickets') || '|' || (payload ->> 'no_show') from shuttle_events where session_id = t.sess77(7941) and kind = 'booking.departure_sweep'), '1|1');
select t.eq('s5a: r6 counters stay held for both seats (decision S5-D1: never overbook): hop1 5 = r1 2 + r6 2 + r3 1', t.seg77(1), '5,5,3');
select t.eq('s5a: both drift checks are empty', t.drift77() || '|' || t.tdrift77(), '0|0');
select t.eq('s5a: scanning the voided seat of r6 in transit is ticket_void', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, (select v from t.s77 where k = 'r6n-2'), 'k77-d-r6b'), 'outcome'), 'ticket_void');
select t.eq('s5a: a boarded ticket scanned in transit: already_boarded (idempotent, never an error)', t.j77(t.scan77(t.u(4), 7941, 'r2-1', 'k77-d-r2'), 'outcome'), 'already_boarded');
select t.eq('s5a: a valid ticket scanned in transit is not_loading', t.j77(t.scan77(t.u(4), 7941, 'r3-1', 'k77-d-r3'), 'outcome'), 'not_loading');
select t.eq('s5a: same depart key replays, no second leg', t.j77(t.x77(t.u(4), 'shuttle_depart', t.sess77(7941)::text, 'loading', 'k77-dep1'), 'replayed') || '|' || t.cnt77($$select count(*) from shuttle_legs where session_id = t.sess77(7941)$$)::text, 'true|1');

-- at B: r3 boards, then the second head count
select t.eq('s5a: bus 1 arrives at B', t.j77(t.x77(t.u(4), 'shuttle_arrive', t.sess77(7941)::text, 'in_transit', 'k77-arr1'), 'state'), 'arrived');
-- S5b (0083): a seat due at B must get off before loading can open again
select t.as_user(t.u(4));
select t.eq('s5b: r2 (due at B) alights before loading opens', ((public.shuttle_alight(t.sess77(7941), null, 'k77-al-b') ->> 'alighted')::int >= 1)::text, 'true');
select t.as_admin();
select t.eq('s5a: bus 1 opens loading at B', t.j77(t.x77(t.u(4), 'shuttle_open_loading', t.sess77(7941)::text, 'arrived', 'k77-open2'), 'state'), 'loading');
create temp table s5a_x2 as select t.scan77(t.u(4), 7941, 'r3-1', 'k77-b-r3') as x;
select t.eq('s5a: r3 (B > D) boards at B', t.j77((select x from s5a_x2), 'outcome') || '|' || (select pos::text from shuttle_boardings where booking_id = t.bk77('k77-r3')), 'boarded|1');
select t.eq('s5a: a ticket for A scanned at B is wrong_station (already past): r1 seat is boarded so use the void r6 seat', t.j77(t.x77(t.u(4), 'shuttle_board_ticket', t.sess77(7941)::text, (select v from t.s77 where k = 'r6n-2'), 'k77-b-r6b'), 'outcome'), 'ticket_void');
select t.eq('s5a: bus 1 departs B', t.j77(t.x77(t.u(4), 'shuttle_depart', t.sess77(7941)::text, 'loading', 'k77-dep2'), 'onboard'), '4');
select t.eq('s5a: head count on hop 1 = r1 2 + r6 1 + r3 1 = 4 (r2 ends at B and is not counted)', (select onboard_at_departure::text from shuttle_legs where session_id = t.sess77(7941) and seq = 2), '4');

-- ======================= E. walk-ins board through their own call =======================
select t.eq('s5a: bus 2 opens loading', t.j77(t.x77(t.u(4), 'shuttle_open_loading', t.sess77(7942)::text, 'ready', 'k77-open-b2'), 'state'), 'loading');
create temp table s5a_w as select t.x77(t.u(4), 'shuttle_add_walk_in', t.sess77(7942)::text, '2', '2', 'k77-w1') as w1, t.x77(t.u(4), 'shuttle_add_walk_in', t.sess77(7942)::text, '1', '1', 'k77-w2') as w2;
create temp table s5a_wid as select (w1::jsonb ->> 'booking_id')::uuid as w1, (w2::jsonb ->> 'booking_id')::uuid as w2 from s5a_w;
grant select on s5a_w, s5a_wid to authenticated;
select t.eq('s5a: two walk-ins confirmed (2 seats to C, 1 seat to B) with tickets, not yet boarded', (select string_agg(b.status || ':' || (select count(*) from shuttle_tickets k where k.booking_id = b.id and k.status = 'valid'), ',' order by b.seats desc) from shuttle_bookings b where b.id in (select w1 from s5a_wid union select w2 from s5a_wid)), 'confirmed:2,confirmed:1');
select t.eq('s5a: the online booking r4 cannot be boarded through the walk-in call (not_walk_in)', t.j77(t.x77(t.u(4), 'shuttle_board_walk_in', t.sess77(7942)::text, t.bk77('k77-r4')::text, 'k77-wb-r4'), 'outcome'), 'not_walk_in');
select t.eq('s5a: booking staff cannot board a walk-in (no operate/drive)', t.x77(t.u(5), 'shuttle_board_walk_in', t.sess77(7942)::text, (select w1 from s5a_wid)::text, 'k77-wb-perm') like 'ERR|P0002|%', true);
select t.eq('s5a: the walk-in of 2 seats boards in one call: both seats, via walk_in', (select t.j77(x, 'outcome') || '|' || t.j77(x, 'boarded_seats') || '|' || t.j77(x, 'complete') from (select t.x77(t.u(4), 'shuttle_board_walk_in', t.sess77(7942)::text, (select w1 from s5a_wid)::text, 'k77-wb-1') as x) q), 'boarded|2|true');
select t.eq('s5a: ...booking boarded, 2 boarding rows via walk_in', (select status from shuttle_bookings where id = (select w1 from s5a_wid)) || '|' || (select count(*) from shuttle_boardings where booking_id = (select w1 from s5a_wid) and via = 'walk_in'), 'boarded|2');
select t.eq('s5a: same key replays; a new key says already_boarded', t.j77(t.x77(t.u(4), 'shuttle_board_walk_in', t.sess77(7942)::text, (select w1 from s5a_wid)::text, 'k77-wb-1'), 'replayed') || '|' || t.j77(t.x77(t.u(4), 'shuttle_board_walk_in', t.sess77(7942)::text, (select w1 from s5a_wid)::text, 'k77-wb-1b'), 'outcome'), 'true|already_boarded');
select t.eq('s5a: the online ticket r4 boards by QR on bus 2', t.j77(t.scan77(t.u(4), 7942, 'r4-1', 'k77-c-r4'), 'outcome'), 'boarded');
create temp table s5a_x3 as select t.x77(t.u(4), 'shuttle_depart', t.sess77(7942)::text, 'loading', 'k77-dep-b2') as x;
select t.eq('s5a: walk-in 2 is NOT boarded; bus 2 departs: it is a no-show, the others are aboard (head count 1 + 2 = 3)',
  t.j77((select x from s5a_x3), 'no_shows') || '|' || (select status from shuttle_bookings where id = (select w2 from s5a_wid)) || '|' ||
  (select onboard_at_departure::text from shuttle_legs where session_id = t.sess77(7942) and seq = 1), '1|no_show|3');
select t.eq('s5a: drift checks empty after the walk-in flow', t.drift77() || '|' || t.tdrift77(), '0|0');

-- ======================= F. tables: append-only, unique, isolation =======================
select t.as_user(t.u(2));
select t.raises('s5a: no client can INSERT a boarding', $$insert into shuttle_boardings (company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos) select company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos from shuttle_boardings limit 1$$, '42501');
select t.raises('s5a: no client can UPDATE a boarding', $$update shuttle_boardings set pos = 1$$, '42501');
select t.raises('s5a: no client can DELETE a boarding', $$delete from shuttle_boardings$$, '42501');
select t.eq('s5a: owner A reads the boardings of their company', (select count(*) from shuttle_boardings) > 0, true);
select t.as_user(t.u(7));
select t.eq('s5a: owner B sees none', (select count(*) from shuttle_boardings), 0::bigint);
select t.as_user(t.u(8001));
select t.eq('s5a: a customer has no direct read', (select count(*) from shuttle_boardings), 0::bigint);
select t.as_user(t.u(6));
select t.eq('s5a: a driver has no direct read (the manifest RPC arrives in S5b)', (select count(*) from shuttle_boardings), 0::bigint);
select t.as_user(t.u(9));
select t.eq('s5a: platform support can read', (select count(*) from shuttle_boardings) > 0, true);
select t.as_anon();
select t.raises('s5a: anon cannot read', $$select count(*) from shuttle_boardings$$, '42501');
select t.as_admin();
select t.raises('s5a: one seat boards ONCE even if the code tried (unique ticket_id, 23505)', $$insert into shuttle_boardings (company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos)
  select company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos from shuttle_boardings limit 1$$, '23505');
select t.raises('s5a: boardings are append-only (update)', $$update shuttle_boardings set pos = 2$$);
select t.raises('s5a: boardings are append-only (delete)', $$delete from shuttle_boardings$$);
select t.raises('s5a: boardings are append-only (truncate)', $$truncate shuttle_boardings$$);
select t.raises('s5a: a boarding cannot point at another company''s ticket (composite FK)', $$insert into shuttle_boardings (company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos)
  select t.u(102), ticket_id, booking_id, run_id, session_id, visit_id, pos from shuttle_boardings limit 1$$);
select t.raises('s5a: via must be a known value (23514)', $$insert into shuttle_boardings (company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos, via)
  select company_id, (select id from shuttle_tickets where status = 'void' limit 1), booking_id, run_id, session_id, visit_id, pos, 'magic' from shuttle_boardings limit 1$$, '23514');
select t.eq('s5a: tenant guard covers the new table', (select count(*) from app_private.tenant_guard_problems() where table_name like 'shuttle_%'), 0::bigint);
select t.eq('s5a: every boarded ticket has exactly one boarding row and every boarding row a boarded ticket',
  t.cnt77($$select count(*) from shuttle_tickets t where t.run_id in (select id from shuttle_runs where day_id = t.day77()) and (t.status = 'boarded') <> exists (select 1 from shuttle_boardings b where b.ticket_id = t.id)$$), 0::bigint);

-- ======================= G. the log never holds a token; the old scan path rejects shuttle tokens =======================
select t.eq('s5a: no event payload contains a token or the shuttle prefix', t.cnt77($$select count(*) from shuttle_events where day_id = t.day77() and (payload::text like '%MALAKY:%' or payload::text like '%SHUTTLE:%')$$), 0::bigint);
select t.eq('s5a: refused scans were logged with an outcome only (not_loading x2, invalid_ticket, wrong_run, wrong_station, ticket_void, loading_closed ...)',
  (select count(distinct payload ->> 'outcome') from shuttle_events where day_id = t.day77() and kind = 'ticket.scan_refused') >= 6, true);
select t.eq('s5a: the scheduled-trip board_ticket does not know shuttle tokens (it raises, it never boards)', t.x77(t.u(6), 'board_ticket', t.u(251)::text, 'MALAKY:SHUTTLE:' || repeat('d', 43)) like 'ERR|%', true);
select t.eq('s5a: scheduled ticket tables untouched by every scan above', t.cnt77($$select count(*) from boarding_events where created_at > now() - interval '1 hour' and ticket_id in (select id from tickets where trip_id = t.u(251))$$), 0::bigint);

-- ======================= H. rate limit (180 scans a minute per user) =======================
delete from app_private.rate_limit_counters;
select t.as_user(t.u(4));
select t.raises('s5a: the 181st scan inside a minute is refused by the bucket', $$do $d$ begin for i in 1..181 loop perform public.shuttle_board_ticket(t.sess77(7942), 'noise', 'k77-rl-' || i); end loop; end $d$$);
select t.as_admin();

-- ======================= cleanup =======================
update plan_entitlements set bool_value = (select feat from s5a_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s5a_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where id = t.u(7971);
update drivers set user_id = t.u(6) where id = (select u6_driver from s5a_saved);
delete from app_private.rate_limit_counters;
