-- 79: Continuous Shuttle S5c (migration 0084): void boarding, MASAR identity card, shuttle plans refused by the old subscription paths. Harness style.
-- Users: u(3) managerA, u(4) operations, u(5) booking staff (confirm, NOT operate/drive), u(6) driver (linked to driver 8651 here), u(7) ownerB.
-- Customers u(8661), u(8665) (company A, created by their first request), u(8662) and u(8663) are profiles WITHOUT a customer row in company A.
-- Own fixtures (ids 86xx): route 8601 (4 stations = positions 0..3), service 8621 (walk-ins on), bus 8641 (capacity 8), driver 8651 (user u6).
select t.as_admin();
delete from t.results where name like 's5c: %';
create temp table s5c_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.rl86() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.msg86(stmt text) returns text language plpgsql as $$ begin execute stmt; return 'no error'; exception when others then return sqlstate || ':' || sqlerrm; end $$;
create or replace function t.day86() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(8621) order by created_at desc limit 1 $$;
create or replace function t.sess86() returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(8641) order by created_at desc limit 1 $$;
create or replace function t.run86() returns uuid language sql security definer as $$ select current_run_id from public.shuttle_vehicle_sessions where id = t.sess86() $$;
create or replace function t.bk86(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.st86(k text) returns text language sql security definer as $$ select status from public.shuttle_bookings where request_key = k $$;
create or replace function t.tst86(k text, i int) returns text language sql security definer as $$ select status from public.shuttle_tickets where booking_id = t.bk86(k) and ticket_index = i $$;
create or replace function t.bd86(k text, i int) returns uuid language sql security definer as $$
  select d.id from public.shuttle_boardings d join public.shuttle_tickets x on x.id = d.ticket_id where d.booking_id = t.bk86(k) and x.ticket_index = i $$;
create or replace function t.seg86() returns text language sql security definer as $$ select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = t.run86() $$;
create or replace function t.drift86() returns bigint language sql security definer as $$
  select (select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = t.day86()))
       + (select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = t.day86())) $$;
create or replace function t.settok86(k text, i int, tok text) returns void language sql security definer as $$
  update public.shuttle_tickets set token_hash = app_private.ticket_token_hash(tok), token_issued_at = now() where booking_id = t.bk86(k) and ticket_index = i $$;
create or replace function t.mid86(p int) returns text language sql security definer as $$ select masar_id from public.profiles where id = t.u(p) $$;
create or replace function t.forge86(p_masar text, p_exp bigint) returns text language plpgsql security definer as $$
declare v_body text; v_key bytea;
begin
  select secret into v_key from app_private.masar_qr_keys where kid = 1;
  v_body := 'MQ1.1.' || p_masar || '.' || p_exp;
  return v_body || '.' || app_private.b64url(app_private.hmac_sha256(v_key, convert_to(v_body, 'UTF8')));
end $$;
create or replace function t.qr86(p int) returns text language sql security definer as $$ select t.forge86(t.mid86(p), extract(epoch from now())::bigint + 60) $$;
create or replace function t.card86(p_user int, p_code text) returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform t.as_user(t.u(p_user));
  begin r := public.shuttle_scan_identity(t.sess86(), p_code);
  exception when others then r := jsonb_build_object('err', sqlstate || ':' || sqlerrm); end;
  perform t.as_admin();
  return r;
end $$;
grant execute on function t.rl86(), t.msg86(text), t.day86(), t.sess86(), t.run86(), t.bk86(text), t.st86(text), t.tst86(text, int), t.bd86(text, int), t.seg86(), t.drift86(),
  t.settok86(text, int, text), t.mid86(int), t.forge86(text, bigint), t.qr86(int), t.card86(int, text) to authenticated, anon;

insert into auth.users (id, email) select t.u(n), 's5c' || n || '@test.dev' from unnest(array[8661, 8662, 8663, 8665]) n on conflict do nothing;
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(8601), t.u(101), 'S5c route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(8611), t.u(101), t.u(8601), 'S5c A', 1, 'both'), (t.u(8612), t.u(101), t.u(8601), 'S5c B', 2, 'both'), (t.u(8613), t.u(101), t.u(8601), 'S5c C', 3, 'both'), (t.u(8614), t.u(101), t.u(8601), 'S5c D', 4, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(8621), t.u(101), t.u(8601), 'S5c Shuttle', 'forward', true, t.u(8611), true);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(8641), t.u(101), 'S5C-1', 8, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values (t.u(8651), t.u(101), t.u(6), 'S5c driver', '+201000086051', 'active');

select t.as_user(t.u(3));
select t.passes('s5c: manager starts the day (1 bus of 8 seats)', $$select public.shuttle_start_day(t.u(8621),
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date),
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8641), 'driver_id', t.u(8651), 'start_station_idx', 0, 'direction', 'forward')), 's5c-start')$$);
select t.as_admin();

-- 0. catalog -----------------------------------------------------------------------------------------------------------------------------------
select t.eq('s5c: the two RPCs are granted to authenticated, not anon', (select count(*) filter (where grantee = 'authenticated') || '/' || count(*) filter (where grantee in ('anon', 'PUBLIC'))
  from information_schema.routine_privileges where routine_schema = 'public' and routine_name in ('shuttle_void_boarding', 'shuttle_scan_identity')), '2/0');
select t.eq('s5c: the plan guard is not callable by clients', (select count(*) from information_schema.routine_privileges where routine_schema = 'app_private' and routine_name = 'shuttle_plan_use_guard'
  and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint);
select t.eq('s5c: the alighting kind check now accepts void', (select count(*) from pg_constraint where conname = 'shuttle_alightings_kind_check' and pg_get_constraintdef(oid) like '%void%'), 1::bigint);
select t.eq('s5c: both subscription tables carry the shuttle-plan trigger', (select count(*) from pg_trigger where tgname = '010_no_shuttle_plan' and not tgisinternal), 2::bigint);

-- 1. requests, confirms, loading ---------------------------------------------------------------------------------------------------------------
select t.rl86(); select t.as_user(t.u(6));
select t.passes('s5c: driver opens loading at A', $$select public.shuttle_open_loading(t.sess86(), 'ready', 's5c-ol1')$$);
select t.as_user(t.u(8661));
select t.passes('s5c: c1 requests A to C, 2 seats', $$select public.shuttle_request_booking(t.run86(), 0, 2, 2, 'S5c Rider', '+201000086610', 'k86-r1')$$);
select t.as_user(t.u(8665));
select t.passes('s5c: c2 requests A to C, 2 seats', $$select public.shuttle_request_booking(t.run86(), 0, 2, 2, 'S5c Second', '+201000086650', 'k86-r2')$$);
select t.as_admin(); select t.rl86(); select t.as_user(t.u(5));
select t.eq('s5c: staff confirms r1', (public.shuttle_decide_booking(t.bk86('k86-r1'), 'confirm', 'k86-d1') ->> 'outcome'), 'confirmed');
select t.eq('s5c: staff confirms r2', (public.shuttle_decide_booking(t.bk86('k86-r2'), 'confirm', 'k86-d2') ->> 'outcome'), 'confirmed');
select t.as_admin();
select t.settok86('k86-r1', 1, 'tok86-r1-seat1-aaaaaaaaaaaaaaaa'); select t.settok86('k86-r1', 2, 'tok86-r1-seat2-aaaaaaaaaaaaaaaa'); select t.settok86('k86-r2', 1, 'tok86-r2-seat1-aaaaaaaaaaaaaaaa');

-- 2. identity card ----------------------------------------------------------------------------------------------------------------------------------
select t.rl86();
select t.eq('s5c: a verified QR of a customer with a booking here -> booking_here, name and masar id', (t.card86(6, t.qr86(8661)) ->> 'verdict') || '/' || (t.card86(6, t.qr86(8661)) -> 'student' ->> 'name') || '/'
  || ((t.card86(6, t.qr86(8661)) -> 'student' ->> 'masar_id') = t.mid86(8661))::text || '/' || (t.card86(6, t.qr86(8661)) ->> 'verified'), 'booking_here/' || (select full_name from public.profiles where id = t.u(8661)) || '/true/true');
select t.eq('s5c: the booking part: 2 seats, 0 boarded, 2 valid, route names', (t.card86(6, t.qr86(8661)) -> 'booking' ->> 'seats') || '/' || (t.card86(6, t.qr86(8661)) -> 'booking' ->> 'boarded_seats') || '/'
  || (t.card86(6, t.qr86(8661)) -> 'booking' ->> 'valid_seats') || '/' || (t.card86(6, t.qr86(8661)) -> 'booking' ->> 'from_name') || '/' || (t.card86(6, t.qr86(8661)) -> 'booking' ->> 'to_name'), '2/0/2/S5c A/S5c C');
select t.eq('s5c: the card never carries a phone', (t.card86(6, t.qr86(8661))::text ~ '\+2010')::text || '/' || (t.card86(6, t.qr86(8661))::text ~* 'phone')::text, 'false/false');
select t.eq('s5c: a typed MSR id gives the same card but verified false', (t.card86(4, t.mid86(8661)) ->> 'verdict') || '/' || (t.card86(4, t.mid86(8661)) ->> 'verified') || '/' || (t.card86(4, lower(t.mid86(8661))) ->> 'kind'), 'booking_here/false/masar_id');
select t.eq('s5c: a profile that is not a customer of this company -> no_booking, name hidden', (t.card86(6, t.qr86(8662)) ->> 'verdict') || '/' || coalesce(t.card86(6, t.qr86(8662)) -> 'student' ->> 'name', 'null'), 'no_booking/null');
select t.eq('s5c: an id that belongs to nobody -> unknown_id, no student', (t.card86(6, 'MSR-AAAA-AAAA') ->> 'verdict') || '/' || coalesce(t.card86(6, 'MSR-AAAA-AAAA') -> 'student' ->> 'name', 'null'), 'unknown_id/null');
select t.eq('s5c: an expired QR -> qr_expired', (t.card86(6, t.forge86(t.mid86(8661), extract(epoch from now())::bigint - 10)) ->> 'verdict'), 'qr_expired');
select t.eq('s5c: a tampered QR -> invalid code (P0002)', (t.card86(6, replace(t.qr86(8661), 'MQ1.1.', 'MQ1.1.X')) ->> 'err'), 'P0002:invalid code');
select t.eq('s5c: garbage -> invalid code (P0002)', (t.card86(6, 'hello') ->> 'err'), 'P0002:invalid code');
select t.eq('s5c: a shuttle TICKET code is not an identity -> invalid code (P0002)', (t.card86(6, 'MALAKY:SHUTTLE:tok86-r1-seat1-aaaaaaaaaaaaaaaa') ->> 'err'), 'P0002:invalid code');
select t.eq('s5c: company B owner -> P0002 session not found', (t.card86(7, t.qr86(8661)) ->> 'err'), 'P0002:session not found');
select t.eq('s5c: booking staff (not operate/drive) -> P0002', (t.card86(5, t.qr86(8661)) ->> 'err'), 'P0002:session not found');
select t.eq('s5c: a customer -> P0002', (t.card86(8661, t.qr86(8661)) ->> 'err'), 'P0002:session not found');
select t.as_anon();
select t.eq('s5c: anon -> 42501', substr(t.msg86($$select public.shuttle_scan_identity(t.sess86(), 'MSR-AAAA-AAAA')$$), 1, 6), '42501:');
select t.as_admin();
select t.eq('s5c: the cards left audit rows without any code or token in them', (select count(*) from audit_logs where action = 'shuttle_session.identity_scanned' and entity_id = t.sess86() and metadata::text !~ 'MQ1|MSR-') , 
  (select count(*) from audit_logs where action = 'shuttle_session.identity_scanned' and entity_id = t.sess86()));
select t.eq('s5c: the card boarded nothing and held nothing', (select count(*) from shuttle_boardings where session_id = t.sess86())::text || '/' || t.st86('k86-r1'), '0/confirmed');

-- 3. fill the bus: c1 both seats, c2 seat 1 only, walk-ins w1 (A>B, 1) and w2 (A>C, 2) --------------------------------------------------------------------
select t.rl86(); select t.as_user(t.u(6));
select t.passes('s5c: walk-in w1 A to B', $$select public.shuttle_add_walk_in(t.sess86(), 1, 1, 'k86-w1')$$);
select t.passes('s5c: walk-in w2 A to C, 2 seats', $$select public.shuttle_add_walk_in(t.sess86(), 2, 2, 'k86-w2')$$);
select t.eq('s5c: c1 seat 1 boards', (public.shuttle_board_ticket(t.sess86(), 'MALAKY:SHUTTLE:tok86-r1-seat1-aaaaaaaaaaaaaaaa', 's5c-b1') ->> 'outcome'), 'boarded');
select t.eq('s5c: c1 seat 2 boards', (public.shuttle_board_ticket(t.sess86(), 'MALAKY:SHUTTLE:tok86-r1-seat2-aaaaaaaaaaaaaaaa', 's5c-b2') ->> 'outcome'), 'boarded');
select t.eq('s5c: c2 seat 1 boards (seat 2 stays unscanned)', (public.shuttle_board_ticket(t.sess86(), 'MALAKY:SHUTTLE:tok86-r2-seat1-aaaaaaaaaaaaaaaa', 's5c-b3') ->> 'outcome'), 'boarded');
select t.eq('s5c: w1 boards', (public.shuttle_board_walk_in(t.sess86(), t.bk86('k86-w1'), 's5c-bw1') ->> 'outcome'), 'boarded');
select t.eq('s5c: w2 boards', (public.shuttle_board_walk_in(t.sess86(), t.bk86('k86-w2'), 's5c-bw2') ->> 'outcome'), 'boarded');
select t.as_admin();
select t.eq('s5c: counters 7,6,0 and no drift', t.seg86() || '/' || t.drift86()::text, '7,6,0/0');
select t.rl86();
select t.eq('s5c: the card now says already boarded for... c1 (both seats scanned, none valid)', (t.card86(6, t.qr86(8661)) ->> 'verdict') || '/' || (t.card86(6, t.qr86(8661)) -> 'booking' ->> 'boarded_seats'), 'already_boarded/2');
select t.eq('s5c: c2 (one seat scanned, one still valid) -> booking_here with 1 boarded 1 valid', (t.card86(6, t.qr86(8665)) ->> 'verdict') || '/' || (t.card86(6, t.qr86(8665)) -> 'booking' ->> 'boarded_seats') || '/' || (t.card86(6, t.qr86(8665)) -> 'booking' ->> 'valid_seats'), 'booking_here/1/1');

-- 4. void ------------------------------------------------------------------------------------------------------------------------------------------
select t.rl86(); select t.as_user(t.u(6));
select t.eq('s5c: the driver cannot void -> P0002', t.msg86($$select public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'scanned by mistake', 's5c-v0')$$), 'P0002:boarding not found');
select t.as_user(t.u(5));
select t.eq('s5c: booking staff cannot void -> P0002', t.msg86($$select public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'scanned by mistake', 's5c-v0b')$$), 'P0002:boarding not found');
select t.as_user(t.u(7));
select t.eq('s5c: company B owner cannot void -> P0002', t.msg86($$select public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'scanned by mistake', 's5c-v0c')$$), 'P0002:boarding not found');
select t.as_user(t.u(3)); select t.rl86();
select t.eq('s5c: a reason is required (22023)', t.msg86($$select public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'x', 's5c-v0d')$$), '22023:invalid input');
select t.eq('s5c: void c1 seat 1 -> voided, booking not ended (seat 2 still aboard)', (public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'scanned by mistake', 's5c-v1') ->> 'outcome') || '/'
  || coalesce(public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'scanned by mistake', 's5c-v1') ->> 'booking_ended_as', 'null'), 'voided/null');
select t.as_admin();
select t.eq('s5c: the seat: ticket void, alighting kind void at the boarding visit, booking still boarded, counters unchanged', t.tst86('k86-r1', 1) || '/' || (select kind from shuttle_alightings where boarding_id = t.bd86('k86-r1', 1))
  || '/' || t.st86('k86-r1') || '/' || t.seg86() || '/' || t.drift86()::text, 'void/void/boarded/7,6,0/0');
select t.eq('s5c: the void is in the audit log with its reason', (select count(*) from audit_logs where action = 'shuttle_boarding.void' and metadata ->> 'reason' = 'scanned by mistake'), 1::bigint);
select t.rl86(); select t.as_user(t.u(3));
select t.eq('s5c: same key again -> replayed true, still one void row', (public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'scanned by mistake', 's5c-v1') ->> 'replayed') || '/'
  || (select count(*) from public.shuttle_alightings where kind = 'void' and booking_id = t.bk86('k86-r1')), 'true/1');
select t.eq('s5c: voiding the same seat with a new key -> not_aboard', t.msg86($$select public.shuttle_void_boarding(t.bd86('k86-r1', 1), 'again', 's5c-v2')$$), '23514:not_aboard');
select t.as_user(t.u(6)); select t.rl86();
select t.eq('s5c: scanning the voided ticket again -> ticket_void (answer, not boarded)', (public.shuttle_board_ticket(t.sess86(), 'MALAKY:SHUTTLE:tok86-r1-seat1-aaaaaaaaaaaaaaaa', 's5c-b1x') ->> 'outcome'), 'ticket_void');
select t.eq('s5c: the manifest no longer lists the voided seat (aboard 5 of the original 6)', (public.shuttle_driver_manifest(t.sess86()) ->> 'aboard_count'), '5');
select t.as_user(t.u(3)); select t.rl86();
select t.eq('s5c: void the LAST seat aboard of c1 -> booking ends as no_show, counters released', (public.shuttle_void_boarding(t.bd86('k86-r1', 2), 'party did not board', 's5c-v3') ->> 'booking_ended_as'), 'no_show');
select t.as_admin();
select t.eq('s5c: c1 is no_show, counters 5,4,0, no drift', t.st86('k86-r1') || '/' || t.seg86() || '/' || t.drift86()::text, 'no_show/5,4,0/0');
select t.rl86(); select t.as_user(t.u(3));
select t.eq('s5c: void c2 seat 1 (the only seat scanned) -> its unscanned seat 2 ticket is voided too', (public.shuttle_void_boarding(t.bd86('k86-r2', 1), 'wrong person', 's5c-v4') ->> 'voided_unscanned_tickets'), '1');
select t.as_admin();
select t.eq('s5c: and the booking is no_show', t.st86('k86-r2'), 'no_show');
select t.as_admin();
select t.eq('s5c: c2 tickets all void, counters 3,2,0, no drift', (select count(*) from shuttle_tickets where booking_id = t.bk86('k86-r2') and status = 'void')::text || '/' || t.seg86() || '/' || t.drift86()::text, '2/3,2,0/0');

-- 5. drive on: w1 gets off at B, w2 at C (one normal, one voided) ---------------------------------------------------------------------------------------
select t.rl86(); select t.as_user(t.u(6));
select t.passes('s5c: depart A', $$select public.shuttle_depart(t.sess86(), 'loading', 's5c-dep1')$$);
select t.eq('s5c: the card while in transit -> not_loading, no student', (t.card86(6, t.qr86(8661)) ->> 'verdict') || '/' || ((t.card86(6, t.qr86(8661)) ->> 'student') is null)::text, 'not_loading/true');
select t.rl86(); select t.as_user(t.u(6));
select t.as_admin();
select t.eq('s5c: the leg A>B counts the 3 seats really aboard (w1 1 + w2 2)', (select onboard_at_departure::text from shuttle_legs where session_id = t.sess86() and seq = 1), '3');
select t.rl86(); select t.as_user(t.u(6));
select t.passes('s5c: arrive B', $$select public.shuttle_arrive(t.sess86(), 'in_transit', 's5c-arr1', null, null)$$);
select t.eq('s5c: w1 alights at B', (public.shuttle_alight(t.sess86(), null, 's5c-al1') ->> 'alighted'), '1');
select t.as_user(t.u(3)); select t.rl86();
select t.eq('s5c: a boarding that already alighted cannot be voided -> not_aboard', t.msg86($$select public.shuttle_void_boarding(t.bd86('k86-w1', 1), 'late fix', 's5c-v5')$$), '23514:not_aboard');
select t.as_user(t.u(6)); select t.rl86();
select t.passes('s5c: loading opens at B', $$select public.shuttle_open_loading(t.sess86(), 'arrived', 's5c-ol2')$$);
select t.passes('s5c: depart B', $$select public.shuttle_depart(t.sess86(), 'loading', 's5c-dep2')$$);
select t.passes('s5c: arrive C', $$select public.shuttle_arrive(t.sess86(), 'in_transit', 's5c-arr2', null, null)$$);
select t.eq('s5c: one seat of w2 alights at C', (public.shuttle_alight(t.sess86(), array[t.bd86('k86-w2', 1)], 's5c-al2') ->> 'alighted'), '1');
select t.as_user(t.u(3)); select t.rl86();
select t.eq('s5c: void the other w2 seat -> the booking ends as completed (one seat did ride)', (public.shuttle_void_boarding(t.bd86('k86-w2', 2), 'did not ride', 's5c-v6') ->> 'booking_ended_as'), 'completed');
select t.as_admin();
select t.eq('s5c: nothing aboard, counters 0,0,0, no drift', t.st86('k86-w2') || '/' || t.seg86() || '/' || t.drift86()::text || '/' || (select count(*) from shuttle_boardings d where d.session_id = t.sess86()
  and not exists (select 1 from shuttle_alightings a where a.boarding_id = d.id))::text, 'completed/0,0,0/0/0');
select t.as_user(t.u(6)); select t.rl86();
select t.passes('s5c: loading opens at C (the voided seat is not aboard, so the aboard guard lets it through)', $$select public.shuttle_open_loading(t.sess86(), 'arrived', 's5c-ol3')$$);
select t.as_admin();

-- 6. shuttle plans are refused by the old subscription paths ------------------------------------------------------------------------------------------
insert into route_plans (id, company_id, route_id, name, price, validity_type, starts_on, ends_on, model) values
  (t.u(8671), t.u(101), t.u(8601), 'S5c shuttle plan', 100, 'range', current_date, current_date + 30, 'shuttle_pair'),
  (t.u(8672), t.u(101), t.u(8601), 'S5c daily plan', 100, 'range', current_date, current_date + 30, 'daily_pair');
insert into route_subscriptions (id, company_id, plan_id, user_id, masar_id, member_name, member_phone, price, currency) values
  (t.u(8681), t.u(101), t.u(8671), t.u(8662), t.mid86(8662), 'S5c sub', '+201000086620', 100, 'EGP'),
  (t.u(8682), t.u(101), t.u(8672), t.u(8663), t.mid86(8663), 'S5c sub 2', '+201000086630', 100, 'EGP');
select t.eq('s5c: a scan row for a SHUTTLE plan subscription is refused by the guard (23514)', t.msg86($$insert into route_subscription_scans (company_id, subscription_id, trip_id, booking_id, direction, service_date)
  values (t.u(101), t.u(8681), gen_random_uuid(), gen_random_uuid(), 'go', current_date)$$), '23514:a shuttle subscription is not valid on scheduled trips');
select t.eq('s5c: the same row for a DAILY plan gets past the guard (it then fails on the missing trip: 23503)', substr(t.msg86($$insert into route_subscription_scans (company_id, subscription_id, trip_id, booking_id, direction, service_date)
  values (t.u(101), t.u(8682), gen_random_uuid(), gen_random_uuid(), 'go', current_date)$$), 1, 5), '23503');
select t.eq('s5c: a booking tied to a SHUTTLE plan subscription is refused by the guard (23514)', substr(t.msg86($$insert into bookings (company_id, subscription_id) values (t.u(101), t.u(8681))$$), 1, 70),
  '23514:a shuttle subscription is not valid on scheduled trips');
select t.eq('s5c: an existing daily-plan booking path is untouched: a booking row without a subscription gets past the guard (fails later on NOT NULL, not 23514)', (t.msg86($$insert into bookings (company_id) values (t.u(101))$$) <> '23514:a shuttle subscription is not valid on scheduled trips')::text, 'true');

-- 7. isolation ---------------------------------------------------------------------------------------------------------------------------------------
select t.as_user(t.u(7));
select t.eq('s5c: company B owner sees no void alightings of company A', (select count(*) from public.shuttle_alightings where kind = 'void'), 0::bigint);
select t.as_admin();
select t.eq('s5c: final: no drift', t.drift86(), 0::bigint);

-- 8. cleanup ---------------------------------------------------------------------------------------------------------------------------------------
select t.as_admin();
select t.rl86();
update drivers set user_id = null where id = t.u(8651);
update drivers set user_id = t.u(6) where id = (select u6_driver from s5c_saved);
update plan_entitlements set bool_value = (select feat from s5c_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s5c_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
