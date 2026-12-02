-- 87: Continuous Shuttle S8b (migration 0093): close a day, reconcile its cash. Harness style (see 86).
-- Users: u(3) manager (config, operate, cash), u(4) operations (operate, NOT config, NOT cash), u(5) booking staff (cash, read; NOT operate/config), u(6) driver of bus 9741,
--        u(7) ownerB, u(8) a student, u(9) platform support.
-- Fixtures 97xx: route 9701 (A B C), service 9721, buses 9741 (6 seats) + 9742 (spare), drivers 9751 (u6) + 9752. Fares A>B 10, A>C 20.
-- Flow: bus 1 carries w1 (A>B x1, due 10) and w2 (A>C x2, due 40); two bookings that start at B stay requested / confirmed and must be swept at close.
select t.as_admin();
delete from t.results where name like 's8b: %';
create temp table s8b_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_buses') as bmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set int_value = 400 where key = 'max_buses' and plan_id = (select id from plans where code = 'professional');   -- earlier suites already hold the company near its bus cap
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.x87(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j87(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.sess87(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.run87() returns uuid language sql security definer as $$
  select r.id from public.shuttle_runs r join public.shuttle_operating_days d on d.id = r.day_id where d.service_id = t.u(9721) and d.status <> 'cancelled' order by r.run_no limit 1 $$;
create or replace function t.day87() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(9721) and status <> 'cancelled' limit 1 $$;
create or replace function t.bk87(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.cnt87(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
create or replace function t.pay87(k text) returns uuid language sql security definer as $$ select id from public.shuttle_payments where idempotency_key = k and kind = 'collect' $$;
create or replace function t.col87(bk text, who uuid, amount numeric, key text) returns text language sql as $$ select t.x87(who, 'shuttle_collect_payment', t.bk87(bk)::text, amount::text, 'cash', key) $$;
create or replace function t.dec87(variadic items text[]) returns text language sql immutable as $$
  select coalesce(jsonb_agg(jsonb_build_object('collector_id', split_part(i, '|', 1), 'method', split_part(i, '|', 2), 'amount', split_part(i, '|', 3)::numeric)), '[]'::jsonb)::text from unnest(items) i $$;
create or replace function t.rec87(who uuid, decl text, note text) returns text language sql as $$ select t.x87(who, 'shuttle_reconcile_day', t.day87()::text, decl, note) $$;
-- run SQL as a user: count, or -1 when refused
create or replace function t.asn87(who uuid, p_sql text) returns bigint language plpgsql as $$
declare n bigint;
begin
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute p_sql into n; perform t.as_admin(); return n;
  exception when others then perform t.as_admin(); return -1; end;
end $$;
grant execute on function t.x87(uuid, text, text[]), t.j87(text, text), t.sess87(int), t.run87(), t.day87(), t.bk87(text), t.cnt87(text), t.pay87(text), t.col87(text, uuid, numeric, text),
  t.dec87(text[]), t.rec87(uuid, text, text), t.asn87(uuid, text) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9701), t.u(101), 'S8b route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9711), t.u(101), t.u(9701), 'S8b A', 1, 'both'), (t.u(9712), t.u(101), t.u(9701), 'S8b B', 2, 'both'), (t.u(9713), t.u(101), t.u(9701), 'S8b C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(9721), t.u(101), t.u(9701), 'S8b Shuttle', 'forward', true, t.u(9711), true);
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values
  (t.u(101), t.u(9721), t.u(9711), t.u(9712), 10), (t.u(101), t.u(9721), t.u(9712), t.u(9713), 15), (t.u(101), t.u(9721), t.u(9711), t.u(9713), 20);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(9741), t.u(101), 'S8B-1', 6, 'active'), (t.u(9742), t.u(101), 'S8B-2', 6, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(9751), t.u(101), t.u(6), 'S8b driver', '+201000097051', 'active'), (t.u(9752), t.u(101), null, 'S8b driver 2', '+201000097052', 'active');

-- ======================= A. day + who may close =======================
select t.eq('s8b: the day starts with two buses', t.x87(t.u(3), 'shuttle_start_day', t.u(9721)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(9741), 'driver_id', t.u(9751), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(9742), 'driver_id', t.u(9752), 'start_station_idx', 0, 'direction', 'forward'))::text, 's8b-start') not like 'ERR%', true);
select t.eq('s8b: the driver cannot close (no operate)', t.x87(t.u(6), 'shuttle_close_day', t.day87()::text) like 'ERR|P0002|%', true);
select t.eq('s8b: booking staff cannot close', t.x87(t.u(5), 'shuttle_close_day', t.day87()::text) like 'ERR|P0002|%', true);
select t.eq('s8b: a student cannot close', t.x87(t.u(8), 'shuttle_close_day', t.day87()::text) like 'ERR|P0002|%', true);
select t.eq('s8b: the other company owner cannot close (day looks absent)', t.x87(t.u(7), 'shuttle_close_day', t.day87()::text) like 'ERR|P0002|%', true);
select t.eq('s8b: anon has no EXECUTE', t.x87(null, 'shuttle_close_day', t.day87()::text) like 'ERR|42501|%', true);
select t.eq('s8b: a null day is malformed (22023)', t.x87(t.u(3), 'shuttle_close_day', null) like 'ERR|22023|%', true);
select t.eq('s8b: an unknown day looks absent', t.x87(t.u(3), 'shuttle_close_day', t.u(9999)::text) like 'ERR|P0002|%', true);

-- ======================= B. blocked while anything is live =======================
select t.eq('s8b: both buses still live: blocked, sessions_live 2, both listed', t.j87(t.x87(t.u(3), 'shuttle_close_day', t.day87()::text), 'outcome') || '|'
  || (t.x87(t.u(3), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,sessions_live}') || '|' || jsonb_array_length(t.x87(t.u(3), 'shuttle_close_day', t.day87()::text)::jsonb #> '{blockers,live_sessions}'), 'blocked|2|2');
select t.eq('s8b: a blocked close changes nothing', (select status from shuttle_operating_days where id = t.day87()), 'open');
select t.eq('s8b: ops opens loading on bus 1', t.j87(t.x87(t.u(4), 'shuttle_open_loading', t.sess87(9741)::text, 'ready', 'k87-open1'), 'state'), 'loading');
select t.eq('s8b: two walk-ins confirmed (A>B x1, A>C x2)', t.j87(t.x87(t.u(4), 'shuttle_add_walk_in', t.sess87(9741)::text, '1', '1', 'k87-w1'), 'outcome')
  || t.j87(t.x87(t.u(4), 'shuttle_add_walk_in', t.sess87(9741)::text, '2', '2', 'k87-w2'), 'outcome'), 'confirmedconfirmed');
-- two bookings that start at B: the bus leaves A without sweeping them
insert into shuttle_bookings (company_id, day_id, run_id, from_pos, to_pos, seats, status, source, request_key)
  select t.u(101), r.day_id, r.id, 1, 2, 1, 'requested', 'request', 'k87-late-req' from shuttle_runs r where r.id = t.run87();
insert into shuttle_bookings (company_id, day_id, run_id, from_pos, to_pos, seats, status, source, request_key)
  select t.u(101), r.day_id, r.id, 1, 2, 1, 'confirmed', 'walk_in', 'k87-late-conf' from shuttle_runs r where r.id = t.run87();
select app_private.shuttle_apply_segments(t.run87(), 1, 2, 1, 1);
select t.eq('s8b: board both walk-ins', t.j87(t.x87(t.u(4), 'shuttle_board_walk_in', t.sess87(9741)::text, t.bk87('k87-w1')::text, 'k87-b1'), 'outcome')
  || t.j87(t.x87(t.u(4), 'shuttle_board_walk_in', t.sess87(9741)::text, t.bk87('k87-w2')::text, 'k87-b2'), 'outcome'), 'boardedboarded');
select t.eq('s8b: bus 1 departs', t.j87(t.x87(t.u(4), 'shuttle_depart', t.sess87(9741)::text, 'loading', 'k87-dep1'), 'state'), 'in_transit');
select t.eq('s8b: in transit: blocked with leg 1, aboard 2', (t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,legs_in_transit}') || '/'
  || (t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,aboard}'), '1/2');
select t.eq('s8b: bus 1 arrives at B', t.j87(t.x87(t.u(4), 'shuttle_arrive', t.sess87(9741)::text, 'in_transit', 'k87-arr1'), 'state'), 'arrived');
select t.eq('s8b: arrived but passengers still aboard: blocked, aboard 2, no leg', t.j87(t.x87(t.u(4), 'shuttle_close_day', t.day87()::text), 'outcome') || '|'
  || (t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,aboard}') || '|' || (t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,legs_in_transit}'), 'blocked|2|0');
select t.eq('s8b: the manager closes the passengers', t.j87(t.x87(t.u(3), 'shuttle_close_aboard', t.sess87(9741)::text, 'end of day', 'k87-ca'), 'outcome'), 'closed');
select t.eq('s8b: nobody aboard but buses live: blocked, aboard 0, sessions 2', t.j87(t.x87(t.u(4), 'shuttle_close_day', t.day87()::text), 'outcome') || '|'
  || (t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,aboard}') || '|' || (t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb #>> '{blockers,sessions_live}'), 'blocked|0|2');
select t.eq('s8b: the pending bookings are untouched by a blocked close', (select string_agg(status, ',' order by request_key) from shuttle_bookings where request_key in ('k87-late-req', 'k87-late-conf')), 'confirmed,requested');

-- ======================= C. cash before the close (driver, manager, booking staff, a void) =======================
select t.eq('s8b: the DRIVER collects 15 on w2 while the bus is still live', t.j87(t.col87('k87-w2', t.u(6), 15, 'k87-c1'), 'outcome'), 'collected');
select t.eq('s8b: reconcile on an open day: not_closed', t.j87(t.rec87(t.u(3), '[]', null), 'outcome'), 'not_closed');
select t.eq('s8b: end both sessions', t.j87(t.x87(t.u(3), 'shuttle_end_session', t.sess87(9741)::text, 'arrived', 'k87-end1'), 'state') || t.j87(t.x87(t.u(3), 'shuttle_end_session', t.sess87(9742)::text, 'ready', 'k87-end2'), 'state'), 'completedcompleted');

-- ======================= D. close =======================
select t.eq('s8b: operations closes the day: swept 1 expired + 1 no_show', t.x87(t.u(4), 'shuttle_close_day', t.day87()::text)::jsonb ->> 'outcome', 'closed');
select t.eq('s8b: day is closed with a time', (select (status = 'closed' and closed_at is not null)::text from shuttle_operating_days where id = t.day87()), 'true');
select t.eq('s8b: the request expired, the confirmed one is a no_show', (select string_agg(status, ',' order by request_key) from shuttle_bookings where request_key in ('k87-late-req', 'k87-late-conf')), 'no_show,expired');
select t.eq('s8b: the boarded passengers are untouched (completed)', (select string_agg(status, ',' order by request_key) from shuttle_bookings where request_key in ('k87-w1', 'k87-w2')), 'completed,completed');
select t.eq('s8b: the sweep released the seats: no counter drift', t.cnt87($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id = t.run87()$$), 0::bigint);
select t.eq('s8b: close logged one day.closed event with the sweep counts', (select (count(*) = 1 and bool_and((payload ->> 'expired') = '1' and (payload ->> 'no_show') = '1'))::text from shuttle_events where day_id = t.day87() and kind = 'day.closed'), 'true');
select t.eq('s8b: closing again answers already_closed, replayed, no second event', t.j87(t.x87(t.u(3), 'shuttle_close_day', t.day87()::text), 'outcome') || '|' || t.j87(t.x87(t.u(3), 'shuttle_close_day', t.day87()::text), 'replayed') || '|'
  || t.cnt87($$select count(*) from shuttle_events where day_id = t.day87() and kind = 'day.closed'$$)::text, 'already_closed|true|1');
select t.eq('s8b: a cancelled-style or unknown state is never closable twice: day still closed', (select status from shuttle_operating_days where id = t.day87()), 'closed');

-- ======================= E. cash after the close is still allowed until reconcile =======================
select t.eq('s8b: manager collects 25, booking staff collects 10 (w1)', t.j87(t.col87('k87-w2', t.u(3), 25, 'k87-c2'), 'outcome') || t.j87(t.col87('k87-w1', t.u(5), 10, 'k87-c3'), 'outcome'), 'collectedcollected');
select t.eq('s8b: the manager voids the DRIVER payment (wrong entry)', t.j87(t.x87(t.u(3), 'shuttle_void_payment', t.pay87('k87-c1')::text, 'wrong entry', 'k87-v1'), 'outcome'), 'voided');
select t.eq('s8b: booking staff collects the 15 again', t.j87(t.col87('k87-w2', t.u(5), 15, 'k87-c4'), 'outcome'), 'collected');
select t.eq('s8b: ledger totals: due 50, collected 50, outstanding 0, no pass, none unpaid', (select concat_ws('/', (c #>> '{cash,totals,due}'), (c #>> '{cash,totals,collected}'), (c #>> '{cash,totals,outstanding}'),
  (c #>> '{cash,totals,pass_bookings}'), (c #>> '{cash,totals,unpaid_bookings}')) from (select t.x87(t.u(3), 'shuttle_day_ledger', t.day87()::text)::jsonb c) z), '50.00/50.00/0/0/0');
select t.eq('s8b: a void counts for the ORIGINAL collector: driver net 0 (no line), manager 25, booking staff 25',
  (select string_agg(x ->> 'collector_id' || ':' || (x ->> 'expected'), ',' order by x ->> 'collector_id') from (select jsonb_array_elements(t.x87(t.u(3), 'shuttle_day_ledger', t.day87()::text)::jsonb #> '{cash,expected}') x) z),
  t.u(3)::text || ':25.00,' || t.u(5)::text || ':25.00');

-- ======================= F. reconcile: who, malformed, mismatch, note =======================
select t.eq('s8b: operations (operate, no config) cannot reconcile', t.rec87(t.u(4), '[]', null) like 'ERR|P0002|%', true);
select t.eq('s8b: booking staff cannot reconcile', t.rec87(t.u(5), '[]', null) like 'ERR|P0002|%', true);
select t.eq('s8b: the driver cannot reconcile', t.rec87(t.u(6), '[]', null) like 'ERR|P0002|%', true);
select t.eq('s8b: the other company owner cannot reconcile', t.rec87(t.u(7), '[]', null) like 'ERR|P0002|%', true);
select t.eq('s8b: platform support cannot reconcile', t.rec87(t.u(9), '[]', null) like 'ERR|P0002|%', true);
select t.eq('s8b: anon has no EXECUTE', t.rec87(null, '[]', null) like 'ERR|42501|%', true);
select t.eq('s8b: malformed input is an error: not an array, negative, bad method, 3 decimals, bad id, duplicate, short note',
  (t.rec87(t.u(3), '{}', null) like 'ERR|22023|%')::text
  || (t.rec87(t.u(3), t.dec87(t.u(3)::text || '|cash|-1'), null) like 'ERR|22023|%')::text
  || (t.rec87(t.u(3), t.dec87(t.u(3)::text || '|bitcoin|1'), null) like 'ERR|22023|%')::text
  || (t.rec87(t.u(3), t.dec87(t.u(3)::text || '|cash|1.234'), null) like 'ERR|22023|%')::text
  || (t.rec87(t.u(3), '[{"collector_id":"nope","method":"cash","amount":1}]', null) like 'ERR|22023|%')::text
  || (t.rec87(t.u(3), t.dec87(t.u(3)::text || '|cash|25', t.u(3)::text || '|cash|25'), null) like 'ERR|22023|%')::text
  || (t.rec87(t.u(3), '[]', 'x') like 'ERR|22023|%')::text, 'truetruetruetruetruetruetrue');
select t.eq('s8b: declaring nothing: mismatch, 2 missing, 0 unknown', t.j87(t.rec87(t.u(3), '[]', null), 'outcome') || '|' || jsonb_array_length(t.rec87(t.u(3), '[]', null)::jsonb -> 'missing')
  || '|' || jsonb_array_length(t.rec87(t.u(3), '[]', null)::jsonb -> 'unknown'), 'declaration_mismatch|2|0');
select t.eq('s8b: wrong method + a stranger: manager cash missing, 2 unknown', t.j87(t.rec87(t.u(3), t.dec87(t.u(3)::text || '|instapay|25', t.u(5)::text || '|cash|25', t.u(8)::text || '|cash|5'), null), 'outcome') || '|'
  || jsonb_array_length(t.rec87(t.u(3), t.dec87(t.u(3)::text || '|instapay|25', t.u(5)::text || '|cash|25', t.u(8)::text || '|cash|5'), null)::jsonb -> 'missing') || '|'
  || jsonb_array_length(t.rec87(t.u(3), t.dec87(t.u(3)::text || '|instapay|25', t.u(5)::text || '|cash|25', t.u(8)::text || '|cash|5'), null)::jsonb -> 'unknown'), 'declaration_mismatch|1|2');
select t.eq('s8b: a difference without a note: note_required', t.j87(t.rec87(t.u(3), t.dec87(t.u(3)::text || '|cash|25', t.u(5)::text || '|cash|20'), null), 'outcome'), 'note_required');
select t.eq('s8b: nothing was written by any refusal, the day is still closed', t.cnt87($$select count(*) from shuttle_reconciliations$$)::text || '/' || (select status from shuttle_operating_days where id = t.day87()), '0/closed');

-- ======================= G. reconcile with a difference =======================
select t.eq('s8b: manager reconciles: booking staff handed in 5 less, with a note', t.j87(t.rec87(t.u(3), t.dec87(t.u(3)::text || '|cash|25', t.u(5)::text || '|cash|20'), 'short 5 EGP, will bring tomorrow'), 'outcome'), 'reconciled');
select t.eq('s8b: day is reconciled', (select status from shuttle_operating_days where id = t.day87()), 'reconciled');
select t.eq('s8b: one reconciliation, two lines, differences 0 and -5', t.cnt87($$select count(*) from shuttle_reconciliations$$)::text || '/' || t.cnt87($$select count(*) from shuttle_reconciliation_lines$$)::text || '/'
  || (select string_agg(difference::text, ',' order by difference) from shuttle_reconciliation_lines), '1/2/-5.00,0.00');
select t.eq('s8b: the reconciliation keeps who, note and totals', (select (reconciled_by = t.u(3) and note = 'short 5 EGP, will bring tomorrow' and due_total = 50 and collected_total = 50 and outstanding_total = 0 and unpaid_bookings = 0)::text from shuttle_reconciliations), 'true');
select t.eq('s8b: the same call again: already_reconciled, replayed, same row, no second', t.j87(t.rec87(t.u(3), t.dec87(t.u(3)::text || '|cash|25', t.u(5)::text || '|cash|20'), 'short 5 EGP, will bring tomorrow'), 'outcome') || '|'
  || t.j87(t.rec87(t.u(3), '[]', null), 'replayed') || '|' || t.cnt87($$select count(*) from shuttle_reconciliations$$)::text, 'already_reconciled|true|1');
select t.eq('s8b: closing a reconciled day answers already_closed', t.j87(t.x87(t.u(3), 'shuttle_close_day', t.day87()::text), 'outcome') || '|' || t.j87(t.x87(t.u(3), 'shuttle_close_day', t.day87()::text), 'status'), 'already_closed|reconciled');

-- ======================= H. a reconciled day locks cash and history =======================
select t.eq('s8b: voiding a payment after reconcile is refused (23514)', t.x87(t.u(3), 'shuttle_void_payment', t.pay87('k87-c3')::text, 'too late', 'k87-v2') like 'ERR|23514|%', true);
select t.raises('s8b: even a direct ledger insert is refused after reconcile (23514)',
  $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key) select t.u(101), t.bk87('k87-w1'), 'collect', 1, 'cash', 'k87-direct'$$, '23514');
select t.eq('s8b: the ledger did not change', t.cnt87($$select count(*) from shuttle_payments p join shuttle_bookings b on b.id = p.booking_id where b.day_id = t.day87()$$), 5::bigint);
select t.raises('s8b: reconciliations are append-only (update)', $$update shuttle_reconciliations set note = 'edited'$$);
select t.raises('s8b: reconciliations are append-only (delete)', $$delete from shuttle_reconciliations$$);
select t.raises('s8b: lines are append-only (update)', $$update shuttle_reconciliation_lines set declared = 0$$);
select t.raises('s8b: lines are append-only (delete)', $$delete from shuttle_reconciliation_lines$$);
select t.raises('s8b: lines are append-only (truncate)', $$truncate shuttle_reconciliation_lines$$);
select t.raises('s8b: a second reconciliation for the day is impossible (unique day)', $$insert into shuttle_reconciliations (company_id, day_id, due_total, collected_total, outstanding_total, pass_bookings, unpaid_bookings) select company_id, id, 0, 0, 0, 0, 0 from shuttle_operating_days where id = t.day87()$$);
select t.raises('s8b: the day cannot go back to closed', $$update shuttle_operating_days set status = 'closed' where id = t.day87()$$, '23514');

-- ======================= I. RLS and the read RPC =======================
select t.eq('s8b: manager reads 1 reconciliation and 2 lines', t.asn87(t.u(3), $$select count(*) from shuttle_reconciliations$$)::text || '/' || t.asn87(t.u(3), $$select count(*) from shuttle_reconciliation_lines$$)::text, '1/2');
select t.eq('s8b: booking staff (shuttle.cash) reads them', t.asn87(t.u(5), $$select count(*) from shuttle_reconciliations$$), 1::bigint);
select t.eq('s8b: operations (no cash) reads none', t.asn87(t.u(4), $$select count(*) from shuttle_reconciliations$$)::text || '/' || t.asn87(t.u(4), $$select count(*) from shuttle_reconciliation_lines$$), '0/0');
select t.eq('s8b: the other company owner reads none', t.asn87(t.u(7), $$select count(*) from shuttle_reconciliations$$)::text || '/' || t.asn87(t.u(7), $$select count(*) from shuttle_reconciliation_lines$$), '0/0');
select t.eq('s8b: a driver and a student read none', t.asn87(t.u(6), $$select count(*) from shuttle_reconciliations$$)::text || '/' || t.asn87(t.u(8), $$select count(*) from shuttle_reconciliations$$), '0/0');
select t.eq('s8b: platform support reads (read-only)', t.asn87(t.u(9), $$select count(*) from shuttle_reconciliations$$), 1::bigint);
select t.eq('s8b: anon is refused', t.asn87(null, $$select count(*) from shuttle_reconciliations$$), -1::bigint);
select t.eq('s8b: no client write: manager insert refused', t.asn87(t.u(3), $$with i as (insert into shuttle_reconciliations (company_id, day_id, due_total, collected_total, outstanding_total, pass_bookings, unpaid_bookings) values (t.u(101), t.day87(), 0, 0, 0, 0, 0) returning 1) select count(*) from i$$), -1::bigint);
select t.eq('s8b: ledger for operations: day + no cash part (no shuttle.cash)', (select (c -> 'cash' = 'null'::jsonb and c #>> '{day,status}' = 'reconciled')::text from (select t.x87(t.u(4), 'shuttle_day_ledger', t.day87()::text)::jsonb c) z), 'true');
select t.eq('s8b: ledger for the manager shows the stored reconciliation with its lines', (select (jsonb_array_length(c #> '{cash,reconciliation,lines}') = 2 and c #>> '{cash,reconciliation,note}' is not null)::text from (select t.x87(t.u(3), 'shuttle_day_ledger', t.day87()::text)::jsonb c) z), 'true');
select t.eq('s8b: ledger refuses a driver, another company and anon', (t.x87(t.u(6), 'shuttle_day_ledger', t.day87()::text) like 'ERR|P0002|%')::text || (t.x87(t.u(7), 'shuttle_day_ledger', t.day87()::text) like 'ERR|P0002|%')::text
  || (t.x87(null, 'shuttle_day_ledger', t.day87()::text) like 'ERR|42501|%')::text, 'truetruetrue');

-- ======================= J. audit + integrity =======================
select t.eq('s8b: close and reconcile are audited, once each', t.cnt87($$select count(*) from audit_logs where action = 'shuttle_day.closed' and entity_id = t.day87()$$)::text || '/'
  || t.cnt87($$select count(*) from audit_logs where action = 'shuttle_day.reconciled' and entity_id = t.day87()$$)::text, '1/1');
select t.eq('s8b: day.reconciled logged once', t.cnt87($$select count(*) from shuttle_events where day_id = t.day87() and kind = 'day.reconciled'$$), 1::bigint);
select t.eq('s8b: no drift in counters or tickets', t.cnt87($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id = t.run87()$$)::text || '/'
  || t.cnt87($$select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where day_id = t.day87())$$)::text, '0/0');

-- restore
update drivers set user_id = null where id = t.u(9751);
update drivers set user_id = t.u(6) where id = (select u6_driver from s8b_saved);
update plan_entitlements set bool_value = (select feat from s8b_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select bmax from s8b_saved) where key = 'max_buses' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s8b_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
