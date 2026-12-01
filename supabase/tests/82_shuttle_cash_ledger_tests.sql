-- 82: Continuous Shuttle S6b (migration 0088): fare due, cash ledger, collect / void, unpaid list, driver cash list. Harness style.
-- Users: u(3) managerA (shuttle.config/operate/cash), u(4) operations (operate, NOT cash), u(5) booking staff (cash, NOT config), u(6) driver of bus 9041 (shuttle.drive only),
-- u(7) ownerB, u(9) platform support, u(8) a student with a shuttle pass. Own fixtures (ids 90xx): route 9001 (A B C), service 9021, bus 9041 (6 seats, driver user u6).
-- Fares (directional, per stop): A>B 10, B>C 15, A>C 20.
select t.as_admin();
delete from t.results where name like 's6b: %';
create temp table s6b_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.x82(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.j82(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.cnt82(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
create or replace function t.sess82() returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(9041) order by created_at desc limit 1 $$;
create or replace function t.bk82(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.pay82(k text) returns uuid language sql security definer as $$ select id from public.shuttle_payments where idempotency_key = k and kind = 'collect' $$;
create or replace function t.bal82(k text) returns text language sql security definer as $$ select bl.due || '/' || bl.collected || '/' || bl.balance from app_private.shuttle_balance(t.bk82(k)) bl $$;
create or replace function t.col82(k text, who uuid, amount numeric, method text, key text, ov boolean default false) returns text language sql as $$
  select t.x82(who, 'shuttle_collect_payment', t.bk82(k)::text, amount::text, method, key, ov::text) $$;
grant execute on function t.x82(uuid, text, text[]), t.j82(text, text), t.cnt82(text), t.sess82(), t.bk82(text), t.pay82(text), t.bal82(text), t.col82(text, uuid, numeric, text, text, boolean) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9001), t.u(101), 'S6b route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9011), t.u(101), t.u(9001), 'S6b A', 1, 'both'), (t.u(9012), t.u(101), t.u(9001), 'S6b B', 2, 'both'), (t.u(9013), t.u(101), t.u(9001), 'S6b C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id) values (t.u(9021), t.u(101), t.u(9001), 'S6b Shuttle', 'forward', true, t.u(9011));
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values
  (t.u(101), t.u(9021), t.u(9011), t.u(9012), 10), (t.u(101), t.u(9021), t.u(9012), t.u(9013), 15), (t.u(101), t.u(9021), t.u(9011), t.u(9013), 20);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(9041), t.u(101), 'S6B-1', 6, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values (t.u(9051), t.u(101), t.u(6), 'S6b driver', '+201000090051', 'active');

select t.eq('s6b: the day starts', t.x82(t.u(3), 'shuttle_start_day', t.u(9021)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(9041), 'driver_id', t.u(9051), 'start_station_idx', 0, 'direction', 'forward'))::text, 's6b-start') not like 'ERR%', true);
select t.eq('s6b: ops opens loading', t.j82(t.x82(t.u(4), 'shuttle_open_loading', t.sess82()::text, 'ready', 'k82-open1'), 'state'), 'loading');

-- ======================= A. fare due is fixed at confirmation =======================
select t.eq('s6b: three walk-ins confirmed (A>B x1, A>C x2, A>C x1)', t.j82(t.x82(t.u(4), 'shuttle_add_walk_in', t.sess82()::text, '1', '1', 'k82-w1'), 'outcome') || t.j82(t.x82(t.u(4), 'shuttle_add_walk_in', t.sess82()::text, '2', '2', 'k82-w2'), 'outcome')
  || t.j82(t.x82(t.u(4), 'shuttle_add_walk_in', t.sess82()::text, '2', '1', 'k82-w3'), 'outcome'), 'confirmedconfirmedconfirmed');
select t.eq('s6b: fare due = fare x seats: 10, 40, 20', (select string_agg(fare_due::text, ',' order by request_key) from shuttle_bookings where request_key in ('k82-w1', 'k82-w2', 'k82-w3')), '10.00,40.00,20.00');
-- a pass booking is never charged: build a live shuttle pass for student u(8) and a subscription-mode booking
insert into route_plans (id, company_id, route_id, name, price, validity_type, starts_on, ends_on, model) values (t.u(9061), t.u(101), t.u(9001), 'S6b pass', 100, 'range', current_date - 1, current_date + 60, 'shuttle_pair');
insert into route_subscriptions (id, company_id, plan_id, user_id, masar_id, member_name, member_phone, status, price, currency, valid_from, valid_to, paid_at)
  select t.u(9062), t.u(101), t.u(9061), t.u(8), p.masar_id, 'S6b student', '+201000090062', 'active', 100, 'EGP', current_date - 1, current_date + 60, now() from profiles p where p.id = t.u(8);
insert into shuttle_bookings (company_id, day_id, run_id, from_pos, to_pos, seats, status, source, request_key, subscription_id, payment_mode)
  select t.u(101), r.day_id, r.id, 0, 1, 1, 'confirmed', 'walk_in', 'k82-pass', t.u(9062), 'subscription' from shuttle_runs r where r.session_id = t.sess82();
select app_private.shuttle_apply_segments((select id from shuttle_runs where session_id = t.sess82()), 0, 1, 1, 1);
select t.eq('s6b: a pass booking has fare_due 0', (select fare_due::text from shuttle_bookings where request_key = 'k82-pass'), '0.00');
select t.raises('s6b: the fare cannot be changed after confirmation (23514)', $$update shuttle_bookings set fare_due = 1 where request_key = 'k82-w1'$$, '23514');
select t.raises('s6b: a negative fare_due is refused by the CHECK (23514)', $$insert into shuttle_bookings (company_id, day_id, run_id, from_pos, to_pos, seats, status, source, request_key, fare_due)
  select t.u(101), r.day_id, r.id, 0, 1, 1, 'requested', 'request', 'k82-neg', -1 from shuttle_runs r where r.session_id = t.sess82()$$, '23514');
-- a trip with no fare row gets 0 (open decision: strict refusal)
delete from shuttle_fares where service_id = t.u(9021) and from_stop_id = t.u(9012) and to_stop_id = t.u(9013);
insert into shuttle_bookings (company_id, day_id, run_id, from_pos, to_pos, seats, status, source, request_key)
  select t.u(101), r.day_id, r.id, 1, 2, 1, 'requested', 'request', 'k82-nofare' from shuttle_runs r where r.session_id = t.sess82();
update shuttle_bookings set status = 'rejected' where request_key = 'k82-nofare';
select t.eq('s6b: a rejected request never gets a fare', (select fare_due::text from shuttle_bookings where request_key = 'k82-nofare'), '0.00');
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values (t.u(101), t.u(9021), t.u(9012), t.u(9013), 15);

-- ======================= B. nothing to collect before boarding / for a pass =======================
select t.eq('s6b: a confirmed (not yet aboard) booking cannot be paid: not_boarded', t.j82(t.col82('k82-w1', t.u(6), 10, 'cash', 'k82-p-early'), 'outcome'), 'not_boarded');
select t.eq('s6b: a pass booking is refused (pass_booking), even for a manager', t.j82(t.col82('k82-pass', t.u(3), 1, 'cash', 'k82-p-pass'), 'outcome'), 'pass_booking');
select t.eq('s6b: refusals wrote no payment row', t.cnt82($$select count(*) from shuttle_payments$$), 0::bigint);
select t.eq('s6b: board the three walk-ins', t.j82(t.x82(t.u(4), 'shuttle_board_walk_in', t.sess82()::text, t.bk82('k82-w1')::text, 'k82-b1'), 'outcome') || t.j82(t.x82(t.u(4), 'shuttle_board_walk_in', t.sess82()::text, t.bk82('k82-w2')::text, 'k82-b2'), 'outcome')
  || t.j82(t.x82(t.u(4), 'shuttle_board_walk_in', t.sess82()::text, t.bk82('k82-w3')::text, 'k82-b3'), 'outcome'), 'boardedboardedboarded');

-- ======================= C. who may collect =======================
select t.eq('s6b: operations staff (operate, no cash, not the driver) cannot', t.col82('k82-w2', t.u(4), 5, 'cash', 'k82-p-ops') like 'ERR|P0002|%', true);
select t.eq('s6b: platform support cannot', t.col82('k82-w2', t.u(9), 5, 'cash', 'k82-p-plat') like 'ERR|P0002|%', true);
select t.eq('s6b: the other company owner cannot (booking looks absent)', t.col82('k82-w2', t.u(7), 5, 'cash', 'k82-p-other') like 'ERR|P0002|%', true);
select t.eq('s6b: a student cannot', t.col82('k82-w2', t.u(8), 5, 'cash', 'k82-p-stu') like 'ERR|P0002|%', true);
select t.eq('s6b: anon has no EXECUTE', t.col82('k82-w2', null, 5, 'cash', 'k82-p-anon') like 'ERR|42501|%', true);
select t.eq('s6b: malformed calls are errors: zero amount, 3 decimals, bad method, blank key', (t.col82('k82-w2', t.u(6), 0, 'cash', 'k82-p-m1') like 'ERR|22023|%')::text || (t.col82('k82-w2', t.u(6), 1.234, 'cash', 'k82-p-m2') like 'ERR|22023|%')::text
  || (t.col82('k82-w2', t.u(6), 5, 'bitcoin', 'k82-p-m3') like 'ERR|22023|%')::text || (t.col82('k82-w2', t.u(6), 5, 'cash', '  ') like 'ERR|22023|%')::text, 'truetruetruetrue');
select t.eq('s6b: nobody has been charged yet', t.cnt82($$select count(*) from shuttle_payments$$), 0::bigint);

-- ======================= D. the driver collects (booking w2, due 40) =======================
select t.eq('s6b: the DRIVER collects 15 cash while the passenger is aboard', t.j82(t.col82('k82-w2', t.u(6), 15, 'cash', 'k82-c1'), 'outcome') || '|' || t.bal82('k82-w2'), 'collected|40.00/15.00/25.00');
select t.eq('s6b: the ledger row has collector, role and time', (select (collected_by = t.u(6) and collected_role = 'driver' and kind = 'collect' and amount = 15 and method = 'cash' and not override)::text from shuttle_payments where idempotency_key = 'k82-c1'), 'true');
select t.eq('s6b: same key again = the original answer, no second row', t.j82(t.col82('k82-w2', t.u(6), 15, 'cash', 'k82-c1'), 'replayed') || '|' || t.cnt82($$select count(*) from shuttle_payments where booking_id = t.bk82('k82-w2')$$)::text, 'true|1');
select t.eq('s6b: same key with another amount is a client bug (22023)', t.col82('k82-w2', t.u(6), 20, 'cash', 'k82-c1') like 'ERR|22023|%', true);
select t.eq('s6b: collecting more than the balance is over_collection (balance named), nothing written', t.j82(t.col82('k82-w2', t.u(6), 30, 'cash', 'k82-c-over0'), 'outcome') || '|' || t.j82(t.col82('k82-w2', t.u(6), 30, 'cash', 'k82-c-over0'), 'balance') || '|' || t.cnt82($$select count(*) from shuttle_payments where booking_id = t.bk82('k82-w2')$$)::text, 'over_collection|25.00|1');
select t.eq('s6b: a driver passing override still gets over_collection (override is for managers)', t.j82(t.col82('k82-w2', t.u(6), 30, 'cash', 'k82-c-over1', true), 'outcome'), 'over_collection');
select t.eq('s6b: booking staff passing override is refused too (no shuttle.config)', t.j82(t.col82('k82-w2', t.u(5), 30, 'cash', 'k82-c-over2', true), 'outcome'), 'over_collection');
select t.eq('s6b: a MANAGER can override: 30 collected', t.j82(t.col82('k82-w2', t.u(3), 30, 'cash', 'k82-c-over3', true), 'outcome') || '|' || t.bal82('k82-w2'), 'collected|40.00/45.00/-5.00');
select t.eq('s6b: the override row is flagged', (select override::text from shuttle_payments where idempotency_key = 'k82-c-over3'), 'true');
-- the manager voids the over-collection
select t.eq('s6b: the DRIVER cannot void', t.x82(t.u(6), 'shuttle_void_payment', t.pay82('k82-c-over3')::text, 'wrong entry', 'k82-v0') like 'ERR|P0002|%', true);
select t.eq('s6b: booking staff (cash, no config) cannot void', t.x82(t.u(5), 'shuttle_void_payment', t.pay82('k82-c-over3')::text, 'wrong entry', 'k82-v1') like 'ERR|P0002|%', true);
select t.eq('s6b: a void needs a reason (22023)', t.x82(t.u(3), 'shuttle_void_payment', t.pay82('k82-c-over3')::text, 'x', 'k82-v2') like 'ERR|22023|%', true);
select t.eq('s6b: the manager voids it: balance back to 25', t.j82(t.x82(t.u(3), 'shuttle_void_payment', t.pay82('k82-c-over3')::text, 'collected twice by mistake', 'k82-v3'), 'outcome') || '|' || t.bal82('k82-w2'), 'voided|40.00/15.00/25.00');
select t.eq('s6b: the void is a reversal ROW (the original is untouched)', (select count(*) filter (where kind = 'void' and amount = 30 and reason = 'collected twice by mistake' and voids_payment_id = t.pay82('k82-c-over3'))::text || '/' || count(*) filter (where kind = 'collect')::text
  from shuttle_payments where booking_id = t.bk82('k82-w2')), '1/2');
select t.eq('s6b: void replay (same key)', t.j82(t.x82(t.u(3), 'shuttle_void_payment', t.pay82('k82-c-over3')::text, 'collected twice by mistake', 'k82-v3'), 'replayed'), 'true');
select t.eq('s6b: a second void of the same payment (new key) = already_voided', t.j82(t.x82(t.u(3), 'shuttle_void_payment', t.pay82('k82-c-over3')::text, 'again', 'k82-v4'), 'outcome'), 'already_voided');
select t.eq('s6b: a void key cannot be reused for another payment (22023)', t.x82(t.u(3), 'shuttle_void_payment', t.pay82('k82-c1')::text, 'wrong entry', 'k82-v3') like 'ERR|22023|%', true);
select t.eq('s6b: the driver collects the exact rest (25): fully paid', t.j82(t.col82('k82-w2', t.u(6), 25, 'cash', 'k82-c2'), 'outcome') || '|' || t.bal82('k82-w2'), 'collected|40.00/40.00/0.00');
select t.eq('s6b: nothing more to collect (already_paid)', t.j82(t.col82('k82-w2', t.u(6), 1, 'cash', 'k82-c3'), 'outcome'), 'already_paid');

-- ======================= E. payment methods come from the company settings =======================
select t.eq('s6b: vodafone_cash is unavailable until the company has that account', t.j82(t.col82('k82-w3', t.u(6), 5, 'vodafone_cash', 'k82-m1'), 'outcome') || '|' || t.j82(t.col82('k82-w3', t.u(6), 5, 'instapay', 'k82-m2'), 'outcome'), 'method_unavailable|method_unavailable');
insert into company_payment_settings (company_id, vodafone_cash_number) values (t.u(101), '+201000090099') on conflict (company_id) do update set vodafone_cash_number = excluded.vodafone_cash_number;
select t.eq('s6b: with the account configured vodafone_cash works; instapay still does not', t.j82(t.col82('k82-w3', t.u(6), 5, 'vodafone_cash', 'k82-m3'), 'outcome') || '|' || t.j82(t.col82('k82-w3', t.u(6), 5, 'instapay', 'k82-m4'), 'outcome') || '|' || t.bal82('k82-w3'), 'collected|method_unavailable|20.00/5.00/15.00');
select t.eq('s6b: the method is recorded on the row', (select method from shuttle_payments where idempotency_key = 'k82-m3'), 'vodafone_cash');

-- ======================= F. departure, arrival, alighting: due at the passenger's stop =======================
select t.eq('s6b: depart (the unboarded pass booking is swept to no_show)', t.j82(t.x82(t.u(4), 'shuttle_depart', t.sess82()::text, 'loading', 'k82-dep1'), 'state'), 'in_transit');
select t.eq('s6b: arrive at B', t.j82(t.x82(t.u(4), 'shuttle_arrive', t.sess82()::text, 'in_transit', 'k82-arr1', null, null), 'state'), 'arrived');
select t.eq('s6b: the driver alights who is due at B (w1)', t.j82(t.x82(t.u(6), 'shuttle_alight', t.sess82()::text, null, 'k82-al1'), 'alighted'), '1');
select t.eq('s6b: w1 is completed and still owes 10', (select status from shuttle_bookings where request_key = 'k82-w1') || '|' || t.bal82('k82-w1'), 'completed|10.00/0.00/10.00');
create temp table s6b_unpaid as select t.x82(t.u(3), 'shuttle_unpaid', t.u(9021)::text) as j;
grant select on s6b_unpaid to authenticated;
select t.eq('s6b: the unpaid list holds w1 only (completed, balance 10)', (select string_agg(((x ->> 'booking_id') = t.bk82('k82-w1')::text)::text || ':' || (x ->> 'balance'), ',') from s6b_unpaid, jsonb_array_elements(j::jsonb -> 'unpaid') x), 'true:10.00');
select t.eq('s6b: unpaid list: exactly one row, balance 10, passenger shown as walk-in (null name), no phone', (select jsonb_array_length(j::jsonb -> 'unpaid')::text || '|' || ((j::jsonb -> 'unpaid' -> 0 ->> 'balance')) || '|' || (position('+2010' in j) = 0)::text from s6b_unpaid), '1|10.00|true');
select t.eq('s6b: totals: due 70, collected 45, outstanding 25 (the no-show pass booking is not counted)', (select (j::jsonb -> 'totals' ->> 'due') || '/' || (j::jsonb -> 'totals' ->> 'collected') || '/' || (j::jsonb -> 'totals' ->> 'outstanding') from s6b_unpaid), '70.00/45.00/25.00');
select t.eq('s6b: collected per collector: the driver 45, the manager 0 net (the void)', (select string_agg((x ->> 'role') || ':' || (x ->> 'collected'), ',' order by x ->> 'role') from s6b_unpaid, jsonb_array_elements(j::jsonb -> 'by_collector') x), 'driver:45.00,manager:0.00');
select t.eq('s6b: by_collector has two collectors', (select jsonb_array_length(j::jsonb -> 'by_collector') from s6b_unpaid), 2);
select t.eq('s6b: operations (no cash) cannot read the unpaid list', t.x82(t.u(4), 'shuttle_unpaid', t.u(9021)::text) like 'ERR|P0002|%', true);
select t.eq('s6b: the driver cannot read the office list', t.x82(t.u(6), 'shuttle_unpaid', t.u(9021)::text) like 'ERR|P0002|%', true);
select t.eq('s6b: the other company cannot', t.x82(t.u(7), 'shuttle_unpaid', t.u(9021)::text) like 'ERR|P0002|%', true);
select t.eq('s6b: booking staff collects the completed w1 at the office', t.j82(t.col82('k82-w1', t.u(5), 10, 'cash', 'k82-c-w1'), 'outcome') || '|' || t.bal82('k82-w1'), 'collected|10.00/10.00/0.00');

-- ======================= G. the driver's cash list =======================
select t.eq('s6b: the driver sees their run: 3 bookings, no phone', (select jsonb_array_length(x::jsonb -> 'rows')::text || '|' || (position('+2010' in x) = 0)::text from (select t.x82(t.u(6), 'shuttle_driver_cash', t.sess82()::text) as x) q), '3|true');
select t.eq('s6b: ...w3 owes 15 and is not due yet (still aboard)', (select (r ->> 'balance') || '|' || (r ->> 'due_now') from (select jsonb_array_elements(t.x82(t.u(6), 'shuttle_driver_cash', t.sess82()::text)::jsonb -> 'rows') r) q where r ->> 'booking_id' = t.bk82('k82-w3')::text), '15.00|false');
select t.eq('s6b: operations (operate) can read it', t.x82(t.u(4), 'shuttle_driver_cash', t.sess82()::text) not like 'ERR%', true);
select t.eq('s6b: booking staff cannot (not operate, not the driver)', t.x82(t.u(5), 'shuttle_driver_cash', t.sess82()::text) like 'ERR|P0002|%', true);
select t.eq('s6b: a student cannot', t.x82(t.u(8), 'shuttle_driver_cash', t.sess82()::text) like 'ERR|P0002|%', true);

-- ======================= H. to the last stop; the driver loses the right when the session ends =======================
select t.eq('s6b: open loading at B, depart, arrive at C', t.j82(t.x82(t.u(4), 'shuttle_open_loading', t.sess82()::text, 'arrived', 'k82-open2'), 'state') || '|' || t.j82(t.x82(t.u(4), 'shuttle_depart', t.sess82()::text, 'loading', 'k82-dep2'), 'state')
  || '|' || t.j82(t.x82(t.u(4), 'shuttle_arrive', t.sess82()::text, 'in_transit', 'k82-arr2', null, null), 'state'), 'loading|in_transit|arrived');
select t.eq('s6b: alight at C: w2 (2 seats) and w3 (1 seat) = 3 seats', t.j82(t.x82(t.u(6), 'shuttle_alight', t.sess82()::text, null, 'k82-al2'), 'alighted'), '3');
select t.eq('s6b: the unpaid list now: w3 only, balance 15 (w2 and w1 are paid)', (select (j::jsonb -> 'unpaid' -> 0 ->> 'balance') || '|' || jsonb_array_length(j::jsonb -> 'unpaid') from (select t.x82(t.u(3), 'shuttle_unpaid', t.u(9021)::text) as j) q), '15.00|1');
select t.eq('s6b: end the session (everyone has alighted)', t.j82(t.x82(t.u(3), 'shuttle_end_session', t.sess82()::text, 'arrived', 'k82-end'), 'state'), 'completed');
select t.eq('s6b: the driver can no longer collect once the session has ended', t.col82('k82-w3', t.u(6), 15, 'cash', 'k82-c-late') like 'ERR|P0002|%', true);
select t.eq('s6b: the office (booking staff) still can: w3 fully paid, nothing unpaid', t.j82(t.col82('k82-w3', t.u(5), 15, 'cash', 'k82-c-w3'), 'outcome') || '|' || t.bal82('k82-w3') || '|' || jsonb_array_length(t.x82(t.u(3), 'shuttle_unpaid', t.u(9021)::text)::jsonb -> 'unpaid')::text, 'collected|20.00/20.00/0.00|0');

-- ======================= I. the ledger itself =======================
select t.as_user(t.u(2));
select t.raises('s6b: no client can INSERT a payment', $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key) values (t.u(101), t.bk82('k82-w1'), 'collect', 1, 'cash', 'k82-hack')$$, '42501');
select t.raises('s6b: no client can UPDATE a payment', $$update shuttle_payments set amount = 1$$, '42501');
select t.raises('s6b: no client can DELETE a payment', $$delete from shuttle_payments$$, '42501');
select t.eq('s6b: the owner reads the ledger', (select count(*) from shuttle_payments) > 0, true);
select t.as_user(t.u(5));
select t.eq('s6b: booking staff (shuttle.cash) reads the ledger', (select count(*) from shuttle_payments) > 0, true);
select t.as_user(t.u(7));
select t.eq('s6b: the other company sees none', (select count(*) from shuttle_payments), 0::bigint);
select t.as_user(t.u(6));
select t.eq('s6b: a driver has no direct read (the RPC gives the driver view)', (select count(*) from shuttle_payments), 0::bigint);
select t.as_user(t.u(4));
select t.eq('s6b: operations (no cash) has no direct read', (select count(*) from shuttle_payments), 0::bigint);
select t.as_user(t.u(9));
select t.eq('s6b: platform support can read', (select count(*) from shuttle_payments) > 0, true);
select t.as_anon();
select t.raises('s6b: anon cannot read', $$select count(*) from shuttle_payments$$, '42501');
select t.as_admin();
select t.raises('s6b: the ledger is append-only (update)', $$update shuttle_payments set amount = 2$$);
select t.raises('s6b: the ledger is append-only (delete)', $$delete from shuttle_payments$$);
select t.raises('s6b: the ledger is append-only (truncate)', $$truncate shuttle_payments$$);
select t.raises('s6b: one key per booking (23505)', $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key) values (t.u(101), t.bk82('k82-w2'), 'collect', 1, 'cash', 'k82-c1')$$, '23505');
select t.raises('s6b: a payment can be voided once (23505)', $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key, voids_payment_id, reason)
  values (t.u(101), t.bk82('k82-w2'), 'void', 30, 'cash', 'k82-dup-void', t.pay82('k82-c-over3'), 'dup')$$, '23505');
select t.raises('s6b: a collect row cannot point at another payment (23514)', $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key, voids_payment_id)
  values (t.u(101), t.bk82('k82-w2'), 'collect', 1, 'cash', 'k82-bad-shape', t.pay82('k82-c1'))$$, '23514');
select t.raises('s6b: a void needs a reason (23514)', $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key, voids_payment_id)
  values (t.u(101), t.bk82('k82-w2'), 'void', 15, 'cash', 'k82-bad-void', t.pay82('k82-c1'))$$, '23514');
select t.raises('s6b: a payment cannot point at another company''s booking (tenant guard)', $$insert into shuttle_payments (company_id, booking_id, kind, amount, method, idempotency_key)
  values (t.u(102), t.bk82('k82-w2'), 'collect', 1, 'cash', 'k82-x-co')$$);
select t.eq('s6b: tenant guard covers the new table', (select count(*) from app_private.tenant_guard_problems() where table_name like 'shuttle_%'), 0::bigint);
select t.eq('s6b: every collect and void is audited', t.cnt82($$select count(*) from audit_logs where action in ('shuttle_payment.collected', 'shuttle_payment.voided') and (metadata ->> 'booking_id')::uuid in (select id from shuttle_bookings where request_key like 'k82-%')$$),
  (select count(*) from shuttle_payments where booking_id in (select id from shuttle_bookings where request_key like 'k82-%')));
select t.eq('s6b: functions are not callable by anon, helpers not by clients', (select count(*) from information_schema.routine_privileges where routine_schema = 'public' and routine_name in ('shuttle_collect_payment', 'shuttle_void_payment', 'shuttle_unpaid', 'shuttle_driver_cash') and grantee = 'anon')
  + (select count(*) from information_schema.routine_privileges where routine_schema = 'app_private' and routine_name in ('shuttle_balance', 'shuttle_set_fare_due') and grantee in ('anon', 'authenticated', 'PUBLIC')), 0::bigint);

-- ======================= cleanup =======================
delete from company_payment_settings where company_id = t.u(101) and vodafone_cash_number = '+201000090099';
update plan_entitlements set bool_value = (select feat from s6b_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s6b_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where id = t.u(9051);
update drivers set user_id = t.u(6) where id = (select u6_driver from s6b_saved);
delete from app_private.rate_limit_counters;
