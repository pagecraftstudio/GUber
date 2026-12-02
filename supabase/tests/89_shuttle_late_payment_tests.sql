-- 89: Continuous Shuttle S8e (migration 0095): a passenger who pays after the day was reconciled. Harness style (see 86/87).
-- Users: u(3) manager (config, operate, cash), u(4) operations (operate, NOT cash), u(5) booking staff (cash), u(6) a driver, u(7) ownerB, u(8) a student.
-- Fixtures 98xx: route 9801 (A B C), service 9821, bus 9841 (+ 9842 spare), driver 9851 (no login). Fare A>B 10.
-- Flow: today's day carries walk-in w1 (A>B, due 10) that nobody pays; the day is closed and reconciled with nothing declared. Tomorrow's day opens later.
select t.as_admin();
delete from t.results where name like 's8e: %';
create temp table s8e_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_buses') as bmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set int_value = 400 where key = 'max_buses' and plan_id = (select id from plans where code = 'professional');   -- earlier suites already hold the company near its bus cap
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');

create or replace function t.x89(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j89(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.sess89(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.run89() returns uuid language sql security definer as $$
  select r.id from public.shuttle_runs r join public.shuttle_operating_days d on d.id = r.day_id where d.service_id = t.u(9821) and d.status <> 'cancelled' order by d.service_date, r.run_no limit 1 $$;
create or replace function t.day89() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(9821) and status <> 'cancelled' order by service_date limit 1 $$;
create or replace function t.bk89(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.cnt89(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
create or replace function t.pay89(k text) returns uuid language sql security definer as $$ select id from public.shuttle_payments where idempotency_key = k and kind = 'collect' $$;
create or replace function t.late89(bk text, who uuid, amount numeric, key text, m text default 'cash') returns text language sql as $$ select t.x89(who, 'shuttle_collect_late_payment', t.bk89(bk)::text, amount::text, m, key) $$;
create or replace function t.col89(bk text, who uuid, amount numeric, key text) returns text language sql as $$ select t.x89(who, 'shuttle_collect_payment', t.bk89(bk)::text, amount::text, 'cash', key) $$;
create or replace function t.dec89(variadic items text[]) returns text language sql immutable as $$
  select coalesce(jsonb_agg(jsonb_build_object('collector_id', split_part(i, '|', 1), 'method', split_part(i, '|', 2), 'amount', split_part(i, '|', 3)::numeric)), '[]'::jsonb)::text from unnest(items) i $$;
create or replace function t.rec89(who uuid, decl text, note text) returns text language sql as $$ select t.x89(who, 'shuttle_reconcile_day', t.day89()::text, decl, note) $$;
-- run SQL as a user: count, or -1 when refused
create or replace function t.asn89(who uuid, p_sql text) returns bigint language plpgsql as $$
declare n bigint;
begin
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute p_sql into n; perform t.as_admin(); return n;
  exception when others then perform t.as_admin(); return -1; end;
end $$;
grant execute on function t.x89(uuid, text, text[]), t.j89(text, text), t.sess89(int), t.run89(), t.day89(), t.bk89(text), t.cnt89(text), t.pay89(text), t.col89(text, uuid, numeric, text),
  t.dec89(text[]), t.rec89(uuid, text, text), t.asn89(uuid, text), t.late89(text, uuid, numeric, text, text) to authenticated, anon;


insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9801), t.u(101), 'S8e route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9811), t.u(101), t.u(9801), 'S8e A', 1, 'both'), (t.u(9812), t.u(101), t.u(9801), 'S8e B', 2, 'both'), (t.u(9813), t.u(101), t.u(9801), 'S8e C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(9821), t.u(101), t.u(9801), 'S8e Shuttle', 'forward', true, t.u(9811), true);
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values
  (t.u(101), t.u(9821), t.u(9811), t.u(9812), 10), (t.u(101), t.u(9821), t.u(9812), t.u(9813), 15), (t.u(101), t.u(9821), t.u(9811), t.u(9813), 20);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(9841), t.u(101), 'S8E-1', 6, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values (t.u(9851), t.u(101), null, 'S8e driver', '+201000098051', 'active');

create or replace function t.today89(plus int) returns text language sql stable as $$
  select ((now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date + plus)::text $$;
grant execute on function t.today89(int) to authenticated, anon;
create or replace function t.dayof89(plus int) returns uuid language sql security definer as $$
  select id from public.shuttle_operating_days where service_id = t.u(9821) and status <> 'cancelled' and service_date = t.today89(plus)::date $$;
grant execute on function t.dayof89(int) to authenticated, anon;

-- ======================= A. today: ride, close, reconcile with nothing handed in =======================
select t.eq('s8e: today starts', t.x89(t.u(3), 'shuttle_start_day', t.u(9821)::text, t.today89(0), jsonb_build_array(jsonb_build_object('bus_id', t.u(9841), 'driver_id', t.u(9851), 'start_station_idx', 0, 'direction', 'forward'))::text, 's8e-start0') not like 'ERR%', true);
select t.eq('s8e: loading', t.j89(t.x89(t.u(4), 'shuttle_open_loading', t.sess89(9841)::text, 'ready', 'k89-open'), 'state'), 'loading');
select t.eq('s8e: walk-in w1 A>B x1', t.j89(t.x89(t.u(4), 'shuttle_add_walk_in', t.sess89(9841)::text, '1', '1', 'k89-w1'), 'outcome'), 'confirmed');
select t.eq('s8e: board', t.j89(t.x89(t.u(4), 'shuttle_board_walk_in', t.sess89(9841)::text, t.bk89('k89-w1')::text, 'k89-b1'), 'outcome'), 'boarded');
select t.eq('s8e: depart', t.j89(t.x89(t.u(4), 'shuttle_depart', t.sess89(9841)::text, 'loading', 'k89-dep'), 'state'), 'in_transit');
select t.eq('s8e: arrive', t.j89(t.x89(t.u(4), 'shuttle_arrive', t.sess89(9841)::text, 'in_transit', 'k89-arr'), 'state'), 'arrived');
select t.eq('s8e: manager closes the passengers', t.j89(t.x89(t.u(3), 'shuttle_close_aboard', t.sess89(9841)::text, 'end of day', 'k89-ca'), 'outcome'), 'closed');
select t.eq('s8e: end session', t.j89(t.x89(t.u(3), 'shuttle_end_session', t.sess89(9841)::text, 'arrived', 'k89-end'), 'state'), 'completed');
select t.eq('s8e: close today', t.j89(t.x89(t.u(3), 'shuttle_close_day', t.day89()::text), 'outcome'), 'closed');
select t.eq('s8e: reconcile with nothing: reconciled, 1 unpaid ride', t.j89(t.rec89(t.u(3), '[]', null), 'outcome') || '|'
  || (select (c #>> '{cash,totals,unpaid_bookings}') from (select t.x89(t.u(3), 'shuttle_day_ledger', t.day89()::text)::jsonb c) z), 'reconciled|1');
select t.eq('s8e: w1 is completed and unpaid (balance 10)', (select (b.status || '/' || bl.balance::text) from shuttle_bookings b, lateral app_private.shuttle_balance(b.id) bl where b.request_key = 'k89-w1'), 'completed/10.00');

-- ======================= B. refusals and the missing next day =======================
select t.eq('s8e: the normal collect is still refused on a reconciled day (23514)', t.col89('k89-w1', t.u(5), 6, 'k89-n1') like 'ERR|23514|%', true);
select t.eq('s8e: late payment with no later day open: no_open_day, nothing written', t.j89(t.late89('k89-w1', t.u(5), 6, 'k89-l0'), 'outcome') || '|' || t.cnt89($$select count(*) from shuttle_payments where idempotency_key like 'k89-%'$$)::text, 'no_open_day|0');
select t.eq('s8e: who may record it: operations, driver, student, other company owner are all refused (P0002)',
  (t.late89('k89-w1', t.u(4), 6, 'k89-l1') like 'ERR|P0002|%')::text || (t.late89('k89-w1', t.u(6), 6, 'k89-l1') like 'ERR|P0002|%')::text
  || (t.late89('k89-w1', t.u(8), 6, 'k89-l1') like 'ERR|P0002|%')::text || (t.late89('k89-w1', t.u(7), 6, 'k89-l1') like 'ERR|P0002|%')::text, 'truetruetruetrue');
select t.eq('s8e: anon has no EXECUTE', t.late89('k89-w1', null, 6, 'k89-l1') like 'ERR|42501|%', true);
select t.eq('s8e: malformed input: zero, 3 decimals, bad method, empty key, null booking',
  (t.late89('k89-w1', t.u(5), 0, 'k') like 'ERR|22023|%')::text || (t.late89('k89-w1', t.u(5), 1.234, 'k') like 'ERR|22023|%')::text
  || (t.late89('k89-w1', t.u(5), 1, 'k', 'bitcoin') like 'ERR|22023|%')::text || (t.late89('k89-w1', t.u(5), 1, '') like 'ERR|22023|%')::text
  || (t.x89(t.u(5), 'shuttle_collect_late_payment', null, '1', 'cash', 'k') like 'ERR|22023|%')::text, 'truetruetruetruetrue');

-- ======================= C. tomorrow opens, the late payment lands there =======================
select t.eq('s8e: tomorrow starts', t.x89(t.u(3), 'shuttle_start_day', t.u(9821)::text, t.today89(1), jsonb_build_array(jsonb_build_object('bus_id', t.u(9841), 'driver_id', t.u(9851), 'start_station_idx', 0, 'direction', 'forward'))::text, 's8e-start1') not like 'ERR%', true);
select t.eq('s8e: over the balance is refused (over_collection), nothing written', t.j89(t.late89('k89-w1', t.u(5), 11, 'k89-l2'), 'outcome'), 'over_collection');
select t.eq('s8e: a method the company does not accept: method_unavailable', t.j89(t.late89('k89-w1', t.u(5), 6, 'k89-l3', 'instapay'), 'outcome'), 'method_unavailable');
select t.eq('s8e: booking staff records 6: collected', t.j89(t.late89('k89-w1', t.u(5), 6, 'k89-l4'), 'outcome'), 'collected');
select t.eq('s8e: it sits on tomorrow''s day and the balance is 4', (select (p.ledger_day_id = t.dayof89(1))::text from shuttle_payments p where p.idempotency_key = 'k89-l4') || '|'
  || (select bl.balance::text from shuttle_bookings b, lateral app_private.shuttle_balance(b.id) bl where b.request_key = 'k89-w1'), 'true|4.00');
select t.eq('s8e: the same press again: replayed, one payment', t.j89(t.late89('k89-w1', t.u(5), 6, 'k89-l4'), 'replayed') || '|' || t.cnt89($$select count(*) from shuttle_payments where idempotency_key = 'k89-l4'$$)::text, 'true|1');
select t.eq('s8e: the key with another amount is refused (22023)', t.late89('k89-w1', t.u(5), 5, 'k89-l4') like 'ERR|22023|%', true);
select t.eq('s8e: the late payment is audited once', t.cnt89($$select count(*) from audit_logs where action = 'shuttle_payment.collected_late'$$), 1::bigint);

-- ======================= D. each day's cash and the frozen history =======================
select t.eq('s8e: today stays reconciled with its original empty reconciliation (1 reconciliation, 0 lines)', t.cnt89($$select count(*) from shuttle_reconciliations where day_id = t.day89()$$)::text || '/' || t.cnt89($$select count(*) from shuttle_reconciliation_lines where reconciliation_id in (select id from shuttle_reconciliations where day_id = t.day89())$$)::text, '1/0');
select t.eq('s8e: today''s expected cash is still empty (the late money is not on it)', (select jsonb_array_length(c #> '{cash,expected}')::text from (select t.x89(t.u(3), 'shuttle_day_ledger', t.day89()::text)::jsonb c) z), '0');
select t.eq('s8e: tomorrow expects booking staff cash 6', (select string_agg((x ->> 'collector_id') || ':' || (x ->> 'expected'), ',') from (select jsonb_array_elements(t.x89(t.u(3), 'shuttle_day_ledger', t.dayof89(1)::text)::jsonb #> '{cash,expected}') x) z), t.u(5)::text || ':6.00');
select t.eq('s8e: voiding the late payment is refused (documented limit, 23514)', t.x89(t.u(3), 'shuttle_void_payment', (select id::text from shuttle_payments where idempotency_key = 'k89-l4'), 'wrong', 'k89-v1') like 'ERR|23514|%', true);
select t.raises('s8e: a direct insert into a reconciled ledger day is refused (23514)',
  $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key, ledger_day_id) select t.u(101), t.bk89('k89-w1'), 'collect', 1, 'cash', 'k89-direct', t.day89()$$, '23514');

-- ======================= E. tomorrow closes and reconciles with the late money =======================
select t.eq('s8e: end tomorrow''s session', t.j89(t.x89(t.u(3), 'shuttle_end_session', t.sess89(9841)::text, 'ready', 'k89-end1'), 'state'), 'completed');
select t.eq('s8e: close tomorrow', t.j89(t.x89(t.u(3), 'shuttle_close_day', t.dayof89(1)::text), 'outcome'), 'closed');
select t.eq('s8e: reconcile tomorrow declaring 6: reconciled', t.j89(t.x89(t.u(3), 'shuttle_reconcile_day', t.dayof89(1)::text, t.dec89(t.u(5)::text || '|cash|6'), null), 'outcome'), 'reconciled');
select t.eq('s8e: tomorrow''s reconciliation: collected 6, due 0', (select (collected_total::text || '/' || due_total::text) from shuttle_reconciliations where day_id = t.dayof89(1)), '6.00/0.00');
select t.eq('s8e: no later day left: the rest of the balance gets no_open_day', t.j89(t.late89('k89-w1', t.u(5), 4, 'k89-l5'), 'outcome'), 'no_open_day');
select t.eq('s8e: no drift in counters or tickets', t.cnt89($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id = t.run89()$$)::text || '/'
  || t.cnt89($$select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where day_id = t.day89())$$)::text, '0/0');

-- restore
update plan_entitlements set bool_value = (select feat from s8e_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select bmax from s8e_saved) where key = 'max_buses' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s8e_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
