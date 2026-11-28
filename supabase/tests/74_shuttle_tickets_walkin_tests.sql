-- 74: Continuous Shuttle S4c (migration 0079): shuttle tickets (one per seat, hash only, rotating display token), walk-ins, ticket drift, day-first wrappers. Harness style.
-- Users: u(3) managerA, u(4) operations (shuttle.operate), u(5) booking staff (shuttle.confirm, NOT operate), u(6) driver (linked here to driver 7851), u(7) ownerB.
-- Customers are fresh auth users u(7901..7904) (company A, created by their first request) and u(7905) (a customer of company B).
-- Own fixtures (ids 78xx): route 7801 (4 stations = positions 0..3, hops 0..2), service 7821, buses 7841/7842 (capacity 4), drivers 7851 (user u6) / 7852.
-- Run 1 = bus 7841, run 2 = bus 7842. Every public RPC call hits a rate-limit bucket, so counters are cleared between sections.
select t.as_admin();
delete from t.results where name like 's4c: %';
create temp table s4c_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 10 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.cnt74(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
create or replace function t.msg74(stmt text) returns text language plpgsql as $$ begin execute stmt; return 'no error'; exception when others then return sqlerrm; end $$;
create or replace function t.rl74() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.day74() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(7821) order by created_at desc limit 1 $$;
create or replace function t.run74(n int) returns uuid language sql security definer as $$ select id from public.shuttle_runs where day_id = t.day74() and run_no = n $$;
create or replace function t.sess74(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.seg74(n int) returns text language sql security definer as $$ select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = t.run74(n) $$;
create or replace function t.bk74(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.st74(k text) returns text language sql security definer as $$ select status from public.shuttle_bookings where request_key = k $$;
create or replace function t.live74(k text) returns bigint language sql security definer as $$ select count(*) from public.shuttle_tickets where booking_id = t.bk74(k) and status <> 'void' $$;
create or replace function t.void74(k text) returns bigint language sql security definer as $$ select count(*) from public.shuttle_tickets where booking_id = t.bk74(k) and status = 'void' and voided_at is not null $$;
create or replace function t.drift74() returns bigint language sql security definer as $$ select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = t.day74()) $$;
create or replace function t.tdrift74() returns bigint language sql security definer as $$ select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = t.day74()) $$;
create or replace function t.hashok74(p_payload text) returns boolean language sql security definer as $$ select exists (select 1 from public.shuttle_tickets where token_hash = app_private.ticket_token_hash(substr(p_payload, 16))) $$;
create or replace function t.req74(p_run int, p_from int, p_to int, p_seats int, p_key text, p_who int) returns text language sql as $$
  select 'select public.shuttle_request_booking(' || quote_literal(t.run74(p_run)) || ', ' || p_from || ', ' || p_to || ', ' || p_seats || ', ' || quote_literal('S4c Customer ' || p_who) || ', '
    || quote_literal('+20100007890' || p_who) || ', ' || quote_literal(p_key) || ')' $$;
grant execute on function t.cnt74(text), t.msg74(text), t.rl74(), t.day74(), t.run74(int), t.sess74(int), t.seg74(int), t.bk74(text), t.st74(text), t.live74(text), t.void74(text), t.drift74(), t.tdrift74(), t.hashok74(text), t.req74(int, int, int, int, text, int) to authenticated, anon;
create table if not exists t.s74 (k text primary key, v text);
alter table t.s74 disable row level security; grant all on t.s74 to anon, authenticated; delete from t.s74;

insert into auth.users (id, email) select t.u(n), 's4c' || n || '@test.dev' from generate_series(7901, 7905) n on conflict do nothing;
insert into customers (id, company_id, user_id, full_name, phone) values (t.u(7955), t.u(102), t.u(7905), 'S4c B customer', '+201000078955');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(7801), t.u(101), 'S4c route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(7811), t.u(101), t.u(7801), 'S4c A', 1, 'both'), (t.u(7812), t.u(101), t.u(7801), 'S4c B', 2, 'both'), (t.u(7813), t.u(101), t.u(7801), 'S4c C', 3, 'both'), (t.u(7814), t.u(101), t.u(7801), 'S4c D', 4, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id) values (t.u(7821), t.u(101), t.u(7801), 'S4c Shuttle', 'forward', true, t.u(7811));
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(7841), t.u(101), 'S4C-1', 4, 'active'), (t.u(7842), t.u(101), 'S4C-2', 4, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(7851), t.u(101), t.u(6), 'S4c driver 1', '+201000078051', 'active'), (t.u(7852), t.u(101), null, 'S4c driver 2', '+201000078052', 'active');

select t.as_user(t.u(3));
select t.passes('s4c: manager starts the day (2 buses of 4 seats)', $$select public.shuttle_start_day(t.u(7821),
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date),
  jsonb_build_array(jsonb_build_object('bus_id', t.u(7841), 'driver_id', t.u(7851), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(7842), 'driver_id', t.u(7852), 'start_station_idx', 0, 'direction', 'forward')), 's4c-start-1')$$);
select t.as_admin();

-- 0. catalog -----------------------------------------------------------------------------------------------------------------------------------
select t.eq('s4c: tenant guard covers tickets', (select count(*) from app_private.tenant_guard_problems() where table_name = 'shuttle_tickets'), 0::bigint);
select t.eq('s4c: clients have no write grant and no grant on the hash column', (select count(*) from information_schema.role_table_grants where table_schema = 'public' and table_name = 'shuttle_tickets'
  and grantee in ('anon', 'authenticated') and privilege_type <> 'SELECT') + (select count(*) from information_schema.column_privileges where table_schema = 'public' and table_name = 'shuttle_tickets'
  and column_name in ('token_hash', 'token_issued_at') and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint);
select t.eq('s4c: the two RPCs are granted to authenticated, not anon', (select count(*) filter (where grantee = 'authenticated') || '/' || count(*) filter (where grantee in ('anon', 'PUBLIC'))
  from information_schema.routine_privileges where routine_schema = 'public' and routine_name in ('shuttle_my_ticket_qr', 'shuttle_add_walk_in')), '2/0');
select t.eq('s4c: the ticket drift check is not callable by clients', (select count(*) from information_schema.routine_privileges where routine_schema = 'app_private'
  and routine_name in ('shuttle_ticket_drift', 'shuttle_tickets_sync', 'shuttle_ticket_guard', 'shuttle_my_ticket_qr_impl') and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint);
select t.eq('s4c: the walk-in rate bucket exists (60 per minute)', (select max_hits || '/' || window_seconds from app_private.rate_limit_policies where bucket = 'shuttle.walkin'), '60/60');
select t.eq('s4c: the four wrappers take the day row first', (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
  and p.proname in ('shuttle_decide_booking', 'shuttle_cancel_booking', 'shuttle_request_booking', 'shuttle_cancel_my_booking') and pg_get_functiondef(p.oid) ilike '%shuttle_operating_days%for share%'), 4::bigint);
select t.eq('s4c: no raw token column anywhere in the table', (select count(*) from information_schema.columns where table_name = 'shuttle_tickets' and column_name in ('token', 'qr_payload', 'payload')), 0::bigint);

-- 1. requests -> confirm issues exactly `seats` tickets in the same transaction ----------------------------------------------------------------------
select t.as_user(t.u(7901));
select t.passes('s4c: c1 requests run 1, A to C, 2 seats', t.req74(1, 0, 2, 2, 'k74-r1', 1));
select t.as_user(t.u(7902));
select t.passes('s4c: c2 requests run 1, B to D, 1 seat', t.req74(1, 1, 3, 1, 'k74-r2', 2));
select t.as_user(t.u(7903));
select t.passes('s4c: c3 requests run 1, A to B, 1 seat', t.req74(1, 0, 1, 1, 'k74-r3', 3));
select t.as_user(t.u(7904));
select t.passes('s4c: c4 requests run 2, A to D, 1 seat', t.req74(2, 0, 3, 1, 'k74-r4', 4));
select t.as_admin();
select t.eq('s4c: requests hold no ticket (this suite''s day only; 0079 back-filled tickets for older suites'' confirmed bookings)', (select count(*) from shuttle_tickets where run_id in (select id from shuttle_runs where day_id = t.day74())), 0::bigint);
select t.rl74();
select t.as_user(t.u(5));
select t.eq('s4c: staff confirms r1', (public.shuttle_decide_booking(t.bk74('k74-r1'), 'confirm', 'k74-d-r1')) ->> 'outcome', 'confirmed');
select t.eq('s4c: staff confirms r2', (public.shuttle_decide_booking(t.bk74('k74-r2'), 'confirm', 'k74-d-r2')) ->> 'outcome', 'confirmed');
select t.eq('s4c: staff rejects r3', (public.shuttle_decide_booking(t.bk74('k74-r3'), 'reject', 'k74-d-r3', 'no')) ->> 'outcome', 'rejected');
select t.eq('s4c: staff confirms r4', (public.shuttle_decide_booking(t.bk74('k74-r4'), 'confirm', 'k74-d-r4')) ->> 'outcome', 'confirmed');
select t.as_admin();
select t.eq('s4c: tickets = seats: r1 2, r2 1, r3 (rejected) 0, r4 1', t.live74('k74-r1') || '/' || t.live74('k74-r2') || '/' || t.live74('k74-r3') || '/' || t.live74('k74-r4'), '2/1/0/1');
select t.eq('s4c: r1 tickets are seats 1 and 2, valid, hash 32 bytes, no token issued yet', (select string_agg(ticket_index || status || octet_length(token_hash) || (token_issued_at is null)::text, ',' order by ticket_index)
  from shuttle_tickets where booking_id = t.bk74('k74-r1')), '1valid32true,2valid32true');
select t.eq('s4c: ticket rows carry the run of their booking', (select count(*) from shuttle_tickets x join shuttle_bookings b on b.id = x.booking_id where x.run_id <> b.run_id), 0::bigint);
select t.eq('s4c: counters 2,3,1 and 0 drift on both checks', t.seg74(1) || '/' || t.drift74()::text || '/' || t.tdrift74()::text, '2,3,1/0/0');
select t.rl74();
select t.as_user(t.u(5));
select t.eq('s4c: replay of the decision issues nothing new', (public.shuttle_decide_booking(t.bk74('k74-r1'), 'confirm', 'k74-d-r1')) ->> 'replayed', 'true');
select t.eq('s4c: a loser deciding again issues nothing new', (public.shuttle_decide_booking(t.bk74('k74-r1'), 'confirm', 'k74-d-r1-late')) ->> 'outcome', 'already_processed');
select t.as_admin();
select t.eq('s4c: still 2 tickets on r1', t.live74('k74-r1'), 2::bigint);
select t.eq('s4c: live tickets of this day = 4 (r1 2, r2 1, r4 1)', (select count(*) from shuttle_tickets where status <> 'void' and run_id in (select id from shuttle_runs where day_id = t.day74())), 4::bigint);

-- 2. the customer shows a ticket: a fresh token per call, old one dies ------------------------------------------------------------------------------
select t.rl74();
select t.as_user(t.u(7901));
insert into t.s74 select 'first', string_agg(qr_payload, ' ' order by ticket_index) from public.shuttle_my_ticket_qr(t.bk74('k74-r1'));
insert into t.s74 select 'second', string_agg(qr_payload, ' ' order by ticket_index) from public.shuttle_my_ticket_qr(t.bk74('k74-r1'));
select t.eq('s4c: one row per seat, all valid, payload starts with the shuttle prefix', (select count(*) || '/' || count(*) filter (where status = 'valid' and qr_payload like 'MALAKY:SHUTTLE:%') from public.shuttle_my_ticket_qr(t.bk74('k74-r1'))), '2/2');
select t.eq('s4c: tokens are 20..200 URL-safe characters', (select bool_and(substr(p, 16) ~ '^[A-Za-z0-9_-]{20,200}$') from public.shuttle_my_ticket_qr(t.bk74('k74-r1')) q, lateral (select q.qr_payload as p) x), true);
select t.as_admin();
select t.eq('s4c: the first token no longer matches any ticket, the latest does', (select (not t.hashok74(split_part(v, ' ', 1)))::text || '/' || (not t.hashok74(split_part(v, ' ', 2)))::text from t.s74 where k = 'first')
  || '/' || (select t.hashok74(split_part(v, ' ', 1))::text from t.s74 where k = 'second'), 'true/true/false');
select t.eq('s4c: (the second payload was also rotated by the calls after it - only the LAST call is live)', (select count(*) from shuttle_tickets where booking_id = t.bk74('k74-r1') and token_issued_at is not null), 2::bigint);
select t.rl74();
select t.as_user(t.u(7901));
select t.raises('s4c: a rejected booking has no tickets to show (23514)', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r3'))$$, 'P0002');
select t.as_user(t.u(7903));
select t.raises('s4c: c3 asking for his rejected booking gets 23514', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r3'))$$, '23514');
select t.raises('s4c: c3 cannot show c1''s ticket (looks like not found)', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r1'))$$, 'P0002');
select t.as_user(t.u(7905));
select t.raises('s4c: a customer of company B cannot show an A ticket', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r1'))$$, 'P0002');
select t.as_user(t.u(3));
select t.raises('s4c: staff cannot mint a customer QR (not their booking)', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r1'))$$, 'P0002');
select t.as_anon();
select t.raises('s4c: anon cannot show a ticket', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r1'))$$, '42501');
select t.as_user(t.u(7902));
select t.eq('s4c: c2 gets his own single ticket', (select count(*) from public.shuttle_my_ticket_qr(t.bk74('k74-r2'))), 1::bigint);

-- 3. the scheduled-trip world never accepts a shuttle token ---------------------------------------------------------------------------------------------
select t.rl74();
select t.as_user(t.u(7901));
insert into t.s74 select 'live', qr_payload from public.shuttle_my_ticket_qr(t.bk74('k74-r1')) order by ticket_index limit 1;
select t.as_admin();
select t.eq('s4c: a shuttle token is not a scheduled ticket token (different table, no hash collision)', (select count(*) from tickets where token_hash = app_private.ticket_token_hash(substr((select v from t.s74 where k = 'live'), 16))
  or token_hash = app_private.ticket_token_hash((select v from t.s74 where k = 'live'))), 0::bigint);
select t.as_user(t.u(6));
select t.raises('s4c: board_ticket refuses the shuttle token (bare)', $$select public.board_ticket(t.u(801), substr((select v from t.s74 where k = 'live'), 16))$$, null);
select t.raises('s4c: board_ticket refuses the shuttle token (with prefix)', $$select public.board_ticket(t.u(801), (select v from t.s74 where k = 'live'))$$, null);
select t.as_user(t.u(3));
select t.eq('s4c: scan_identity does not recognise a shuttle token as a person', t.msg74($$select public.scan_identity((select v from t.s74 where k = 'live'), t.u(801))$$) <> 'no error'
  or (public.scan_identity((select v from t.s74 where k = 'live'), t.u(801)) ->> 'ok') is distinct from 'true', true);
select t.as_admin();
select t.eq('s4c: the shuttle ticket is still valid after those attempts', (select status from shuttle_tickets where booking_id = t.bk74('k74-r1') and ticket_index = 1), 'valid');

-- 4. cancel voids the live tickets, counters released ---------------------------------------------------------------------------------------------------
select t.rl74();
select t.as_user(t.u(7902));
select t.eq('s4c: c2 cancels his confirmed booking', (public.shuttle_cancel_my_booking(t.bk74('k74-r2'), 'k74-cx-r2-0001')) ->> 'outcome', 'cancelled');
select t.raises('s4c: ...and can no longer show a ticket (23514)', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r2'))$$, '23514');
select t.as_user(t.u(5));
select t.eq('s4c: staff cancels r4', (public.shuttle_cancel_booking(t.bk74('k74-r4'), 'k74-sc-r4', 'bus changed')) ->> 'outcome', 'cancelled');
select t.as_admin();
select t.eq('s4c: tickets of r2 and r4 are void with a stamp, none live', t.void74('k74-r2') || '/' || t.live74('k74-r2') || '/' || t.void74('k74-r4') || '/' || t.live74('k74-r4'), '1/0/1/0');
select t.eq('s4c: counters back to 2,2,0 (only r1 left), drift 0/0', t.seg74(1) || '/' || t.drift74()::text || '/' || t.tdrift74()::text, '2,2,0/0/0');

-- 5. walk-ins -----------------------------------------------------------------------------------------------------------------------------------------
select t.rl74();
select t.as_user(t.u(6));
select t.raises('s4c: walk-in while the bus is still ready (not loading) is refused', $$select public.shuttle_add_walk_in(t.sess74(7841), 2, 1, 'k74-w-early')$$, '23514');
select t.as_user(t.u(3));
select t.passes('s4c: bus 1 opens loading at A', $$select public.shuttle_open_loading(t.sess74(7841), 'ready', 'k74-b1-ol')$$);
select t.rl74();
select t.as_user(t.u(5));
select t.raises('s4c: booking staff (confirm, no operate, not the driver) cannot add a walk-in', $$select public.shuttle_add_walk_in(t.sess74(7841), 1, 1, 'k74-w-bk')$$, 'P0002');
select t.as_user(t.u(7901));
select t.raises('s4c: a customer cannot add a walk-in', $$select public.shuttle_add_walk_in(t.sess74(7841), 1, 1, 'k74-w-cust')$$, 'P0002');
select t.as_user(t.u(7));
select t.raises('s4c: owner B cannot add a walk-in on an A bus', $$select public.shuttle_add_walk_in(t.sess74(7841), 1, 1, 'k74-w-ownb')$$, 'P0002');
select t.as_anon();
select t.raises('s4c: anon cannot add a walk-in', $$select public.shuttle_add_walk_in(t.sess74(7841), 1, 1, 'k74-w-anon')$$, '42501');
select t.as_user(t.u(6));
select t.raises('s4c: the driver of ANOTHER bus cannot add a walk-in to this one', $$select public.shuttle_add_walk_in(t.sess74(7842), 1, 1, 'k74-w-other')$$, 'P0002');
select t.as_admin();
select t.eq('s4c: refused walk-ins wrote nothing', (select count(*) from shuttle_bookings where source = 'walk_in'), 0::bigint);
select t.as_user(t.u(4));
select t.eq('s4c: operations (shuttle.operate) adds a walk-in A to B, 1 seat', (public.shuttle_add_walk_in(t.sess74(7841), 1, 1, 'k74-w-ops')) ->> 'outcome', 'confirmed');
select t.as_user(t.u(6));
select t.eq('s4c: the driver of this bus asks for 2 seats A to C but only 1 is free on hop 0: no_capacity, with the free number', (public.shuttle_add_walk_in(t.sess74(7841), 2, 2, 'k74-w0')) ->> 'outcome' || '/' || ((public.shuttle_add_walk_in(t.sess74(7841), 2, 2, 'k74-w0')) ->> 'free_seats'), 'no_capacity/1');
select t.eq('s4c: the driver adds 1 seat A to C: confirmed', (public.shuttle_add_walk_in(t.sess74(7841), 2, 1, 'k74-w1')) ->> 'outcome', 'confirmed');
select t.eq('s4c: the bus is now full on hops 0 and 1: another seat is no_capacity (free 0)', ((public.shuttle_add_walk_in(t.sess74(7841), 2, 1, 'k74-w2')) ->> 'outcome') || '/' || ((public.shuttle_add_walk_in(t.sess74(7841), 3, 1, 'k74-w3')) ->> 'outcome'), 'no_capacity/no_capacity');
select t.eq('s4c: same key again = same booking (replayed)', (public.shuttle_add_walk_in(t.sess74(7841), 2, 1, 'k74-w1')) ->> 'replayed', 'true');
select t.raises('s4c: a request key cannot be reused as a walk-in key (22023)', $$select public.shuttle_add_walk_in(t.sess74(7841), 2, 1, 'k74-r1')$$, '22023');
select t.as_admin();
select t.eq('s4c: walk-in rows: confirmed, source walk_in, no customer, boarding at the bus position 0, decided by the actor',
  (select string_agg(status || source || (customer_id is null)::text || from_pos || to_pos || seats || (decided_by is not null)::text, ',' order by request_key) from shuttle_bookings where source = 'walk_in'), 'confirmedwalk_intrue011true,confirmedwalk_intrue021true');
select t.eq('s4c: no_capacity created no row (2 walk-ins exist)', (select count(*) from shuttle_bookings where source = 'walk_in'), 2::bigint);
select t.eq('s4c: walk-in tickets issued by the trigger: 1 + 1', t.live74('k74-w-ops') || '/' || t.live74('k74-w1'), '1/1');
select t.eq('s4c: counters 4,3,0 (r1 2 + ops 1 + w1 1 on hop 0; r1 2 + w1 1 on hop 1), drift 0/0', t.seg74(1) || '/' || t.drift74()::text || '/' || t.tdrift74()::text, '4,3,0/0/0');
select t.eq('s4c: events and audit for walk-ins', (select count(*) from shuttle_events where kind = 'booking.walk_in' and day_id = t.day74()) || '/' || (select count(*) from audit_logs where action = 'shuttle_booking.walk_in'), '2/2');
select t.rl74();
select t.as_user(t.u(6));
select t.raises('s4c: destination not ahead (22023)', $$select public.shuttle_add_walk_in(t.sess74(7841), 0, 1, 'k74-v-back')$$, '22023');
select t.raises('s4c: destination beyond the last station (22023)', $$select public.shuttle_add_walk_in(t.sess74(7841), 4, 1, 'k74-v-far')$$, '22023');
select t.raises('s4c: zero seats (22023)', $$select public.shuttle_add_walk_in(t.sess74(7841), 2, 0, 'k74-v-zero')$$, '22023');
select t.raises('s4c: 21 seats (22023)', $$select public.shuttle_add_walk_in(t.sess74(7841), 2, 21, 'k74-v-many')$$, '22023');
select t.raises('s4c: empty key (22023)', $$select public.shuttle_add_walk_in(t.sess74(7841), 2, 1, '  ')$$, '22023');
select t.as_user(t.u(3));
select t.passes('s4c: loading is closed', $$select public.shuttle_close_loading(t.sess74(7841), 'loading', 'k74-b1-cl')$$);
select t.eq('s4c: with loading closed a walk-in is refused', t.msg74($$select public.shuttle_add_walk_in(t.sess74(7841), 2, 1, 'k74-w-closed')$$), 'loading is closed');

-- 6. departure: nobody boards in S4, so the sweep turns every unboarded confirmed booking into no_show and voids its tickets ----------------------------------
select t.rl74();
select t.passes('s4c: bus 1 departs from A', $$select public.shuttle_depart(t.sess74(7841), 'loading', 'k74-b1-dep')$$);
select t.as_admin();
select t.eq('s4c: r1, the ops walk-in and the driver walk-in are no_show', t.st74('k74-r1') || '/' || t.st74('k74-w-ops') || '/' || t.st74('k74-w1'), 'no_show/no_show/no_show');
select t.eq('s4c: all their tickets are void, counters released, drift 0/0', (select count(*) from shuttle_tickets where booking_id in (t.bk74('k74-r1'), t.bk74('k74-w-ops'), t.bk74('k74-w1')) and status <> 'void') || '/' || t.seg74(1) || '/' || t.drift74()::text || '/' || t.tdrift74()::text, '0/0,0,0/0/0');
select t.as_user(t.u(7901));
select t.raises('s4c: a no-show booking has no ticket to show', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r1'))$$, '23514');
select t.as_user(t.u(6));
select t.eq('s4c: in transit a walk-in is refused (only while loading)', t.msg74($$select public.shuttle_add_walk_in(t.sess74(7841), 3, 1, 'k74-w-moving')$$), 'walk-ins are only possible while the bus is loading');

-- 7. boarded tickets and the guard -----------------------------------------------------------------------------------------------------------------------
select t.rl74();
select t.as_user(t.u(7903));
select t.passes('s4c: c3 requests run 2, A to B', t.req74(2, 0, 1, 1, 'k74-r6', 3));
select t.as_user(t.u(5));
select t.eq('s4c: staff confirms it', (public.shuttle_decide_booking(t.bk74('k74-r6'), 'confirm', 'k74-d-r6')) ->> 'outcome', 'confirmed');
select t.as_admin();
select t.passes('s4c: a ticket may become boarded (S5 will do this)', $$update shuttle_tickets set status = 'boarded' where booking_id = t.bk74('k74-r6')$$);
select t.as_user(t.u(7903));
select t.eq('s4c: a boarded seat is listed without a payload', (select status || '/' || (qr_payload is null)::text from public.shuttle_my_ticket_qr(t.bk74('k74-r6'))), 'boarded/true');
select t.as_admin();
select t.raises('s4c: boarded -> valid is refused', $$update shuttle_tickets set status = 'valid' where booking_id = t.bk74('k74-r6')$$, '23514');
select t.raises('s4c: a boarded ticket keeps its token', $$update shuttle_tickets set token_hash = sha256('x'::bytea) where booking_id = t.bk74('k74-r6')$$, '23514');
select t.raises('s4c: a ticket cannot move to another booking', format($$update shuttle_tickets set booking_id = %L where booking_id = t.bk74('k74-r6')$$, t.bk74('k74-r1')), '23514');
select t.raises('s4c: a ticket cannot change its seat number', $$update shuttle_tickets set ticket_index = 2 where booking_id = t.bk74('k74-r6')$$, '23514');
select t.raises('s4c: a void ticket cannot come back', $$update shuttle_tickets set status = 'valid', voided_at = null where booking_id = t.bk74('k74-r2')$$, '23514');
select t.raises('s4c: a void ticket keeps its token', $$update shuttle_tickets set token_hash = sha256('y'::bytea) where booking_id = t.bk74('k74-r2')$$, '23514');
select t.raises('s4c: tickets cannot be deleted', $$delete from shuttle_tickets$$, null);
select t.raises('s4c: tickets cannot be truncated', $$truncate shuttle_tickets$$, null);
select t.raises('s4c: two tickets cannot share a token hash (unique)', $$insert into shuttle_tickets (company_id, booking_id, run_id, ticket_index, token_hash) select company_id, booking_id, run_id, 9, token_hash from shuttle_tickets limit 1$$, '23505');
select t.raises('s4c: a ticket needs a 32-byte hash (check)', $$insert into shuttle_tickets (company_id, booking_id, run_id, ticket_index, token_hash) select company_id, id, run_id, 9, '\x00'::bytea from shuttle_bookings limit 1$$, '23514');

-- 8. ticket drift is detected, and healed bookings stay healthy ---------------------------------------------------------------------------------------------
select t.rl74();
select t.as_user(t.u(7904));
select t.passes('s4c: c4 requests run 2, B to C, 1 seat', t.req74(2, 1, 2, 1, 'k74-r7', 4));
select t.as_user(t.u(5));
select t.eq('s4c: staff confirms it', (public.shuttle_decide_booking(t.bk74('k74-r7'), 'confirm', 'k74-d-r7')) ->> 'outcome', 'confirmed');
select t.as_admin();
update shuttle_tickets set status = 'void', voided_at = now() where booking_id = t.bk74('k74-r7');
select t.eq('s4c: a confirmed booking with no live ticket shows up in the drift check', t.tdrift74(), 1::bigint);
select t.rl74();
select t.as_user(t.u(5));
select t.eq('s4c: cancelling it heals the drift (no live tickets expected for a cancelled booking)', (public.shuttle_cancel_booking(t.bk74('k74-r7'), 'k74-sc-r7', 'cleanup')) ->> 'outcome', 'cancelled');
select t.as_admin();
select t.eq('s4c: ticket drift empty again', t.tdrift74(), 0::bigint);

-- 9. reads --------------------------------------------------------------------------------------------------------------------------------------------------
select t.as_user(t.u(5));
select t.eq('s4c: staff reads ticket metadata', (select count(*) from shuttle_tickets) > 0, true);
select t.raises('s4c: ...but not the hash (column privilege)', $$select token_hash from shuttle_tickets$$, '42501');
select t.raises('s4c: ...nor the issue time', $$select token_issued_at from shuttle_tickets$$, '42501');
select t.as_user(t.u(7901));
select t.eq('s4c: a customer reads no ticket rows directly', (select count(*) from shuttle_tickets), 0::bigint);
select t.as_user(t.u(6));
select t.eq('s4c: the driver reads no ticket rows', (select count(*) from shuttle_tickets), 0::bigint);
select t.as_user(t.u(7));
select t.eq('s4c: owner B sees none', (select count(*) from shuttle_tickets), 0::bigint);
select t.as_user(t.u(9));
select t.eq('s4c: platform support can read metadata', (select count(*) from shuttle_tickets) > 0, true);
select t.as_anon();
select t.raises('s4c: anon cannot select tickets', $$select count(*) from shuttle_tickets$$, '42501');
select t.as_user(t.u(2));
select t.raises('s4c: owner cannot insert a ticket', $$insert into shuttle_tickets (company_id, booking_id, run_id, ticket_index, token_hash) select company_id, id, run_id, 1, sha256('z'::bytea) from shuttle_bookings limit 1$$, '42501');
select t.raises('s4c: owner cannot void a ticket by updating it', $$update shuttle_tickets set status = 'void', voided_at = now()$$, '42501');

-- 10. a closed day refuses tickets and walk-ins ---------------------------------------------------------------------------------------------------------------
select t.as_admin();
select t.rl74();
update shuttle_operating_days set status = 'closed', closed_at = now() where id = t.day74();
select t.as_user(t.u(7903));
select t.raises('s4c: no ticket for a booking of a closed day', $$select * from public.shuttle_my_ticket_qr(t.bk74('k74-r6'))$$, '23514');

-- 11. cleanup ---------------------------------------------------------------------------------------------------------------------------------------------------
select t.as_admin();
select t.rl74();
update drivers set user_id = null where id = t.u(7851);
update drivers set user_id = t.u(6) where id = (select u6_driver from s4c_saved);
update plan_entitlements set bool_value = (select feat from s4c_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s4c_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
