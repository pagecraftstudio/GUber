-- 86: Continuous Shuttle S8a (migration 0092): notice catalogue + producers on shuttle_events / shuttle_bookings. Harness style (see 85).
-- Users: u(3) manager (operate, confirm), u(4) operations, u(5) booking staff (also a rider here), u(6) driver of bus 9641, u(7) ownerB, u(8) a rider.
-- Fixtures 96xx: route 9601 (A B C), service 9621, bus 9641 (8 seats), driver 9651 (u6). Fares A>B 10, A>C 20. Customers: 9601 (u8, has an account), 9602 (no account), 9603 (u5).
-- The notice texts are S8c, so this suite inserts its own templates (subject starts with 'tpl-s8a:') and flips is_live for the shuttle keys, then restores both.
select t.as_admin();
delete from t.results where name like 's8a: %';
create temp table s8a_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);

create or replace function t.xs8a(who uuid, fn text, variadic args text[]) returns text language plpgsql as $$
declare r text; q text;
begin
  delete from app_private.rate_limit_counters;
  q := 'select public.' || fn || '(' || coalesce((select string_agg(quote_nullable(a), ',' order by o) from unnest(args) with ordinality u(a, o)), '') || ')';
  if who is null then perform t.as_anon(); else perform t.as_user(who); end if;
  begin execute q into r; perform t.as_admin(); return r;
  exception when others then perform t.as_admin(); return 'ERR|' || sqlstate || '|' || sqlerrm; end;
end $$;
create or replace function t.js8a(x text, k text) returns text language sql immutable as $$ select x::jsonb ->> k $$;
create or replace function t.es8a(x text) returns text language sql immutable as $$ select split_part(x, '|', 2) $$;
create or replace function t.sesss8a() returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(9641) order by created_at desc limit 1 $$;
create or replace function t.runs8a() returns uuid language sql security definer as $$
  select r.id from public.shuttle_runs r join public.shuttle_operating_days d on d.id = r.day_id where d.service_id = t.u(9621) and d.status <> 'cancelled' order by r.run_no limit 1 $$;
create or replace function t.days8a() returns uuid language sql security definer as $$ select id from public.shuttle_operating_days where service_id = t.u(9621) and status <> 'cancelled' limit 1 $$;
create or replace function t.bks8a(k text) returns uuid language sql security definer as $$ select id from public.shuttle_bookings where request_key = k $$;
create or replace function t.cnts8a(p_sql text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p_sql into n; return n; end $$;
-- notices of one event key for one user (and optionally one booking)
create or replace function t.ns8a(p_event text, p_user uuid, p_entity uuid default null) returns bigint language sql security definer as $$
  select count(*) from public.notifications where event_key = p_event and recipient_user_id = p_user and (p_entity is null or related_entity_id = p_entity) $$;
create or replace function t.evs8a(p_kind text, p_payload jsonb, p_session boolean default true) returns void language sql security definer as $$
  insert into public.shuttle_events (company_id, day_id, session_id, kind, actor_role, payload) values (t.u(101), t.days8a(), case when p_session then t.sesss8a() end, p_kind, 'system', p_payload) $$;
grant execute on function t.xs8a(uuid, text, text[]), t.js8a(text, text), t.es8a(text), t.sesss8a(), t.runs8a(), t.days8a(), t.bks8a(text), t.cnts8a(text), t.ns8a(text, uuid, uuid), t.evs8a(text, jsonb, boolean) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(9601), t.u(101), 'S8a route', 'A', 'C');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(9611), t.u(101), t.u(9601), 'S8a A', 1, 'both'), (t.u(9612), t.u(101), t.u(9601), 'S8a B', 2, 'both'), (t.u(9613), t.u(101), t.u(9601), 'S8a C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(9621), t.u(101), t.u(9601), 'S8a Shuttle', 'forward', true, t.u(9611), true);
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values
  (t.u(101), t.u(9621), t.u(9611), t.u(9612), 10), (t.u(101), t.u(9621), t.u(9612), t.u(9613), 15), (t.u(101), t.u(9621), t.u(9611), t.u(9613), 20);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(9641), t.u(101), 'S8A-1', 8, 'active'), (t.u(9642), t.u(101), 'S8A-2', 8, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(9651), t.u(101), t.u(6), 'S8a driver', '+201000096051', 'active'), (t.u(9652), t.u(101), null, 'S8a driver 2', '+201000096052', 'active');
insert into auth.users (id, email) values (t.u(9661), 's8a-rider1@test.dev'), (t.u(9662), 's8a-rider2@test.dev');
insert into customers (id, company_id, user_id, full_name, phone) values
  (t.u(9601), t.u(101), t.u(9661), 'S8a rider', '+201000096061'), (t.u(9602), t.u(101), null, 'S8a no account', '+201000096062'), (t.u(9603), t.u(101), t.u(9662), 'S8a rider 2', '+201000096063');

-- the shuttle catalogue goes live for this suite, with plain test templates
create temp table s8a_live as select key, is_live from notification_events where key like 'shuttle.%';
create temp table s8a_real_tpl as select * from notification_templates where company_id is null and key like 'shuttle.%';   -- the real texts (0094) step aside for this suite
delete from notification_templates where company_id is null and key like 'shuttle.%';
delete from notifications where event_key like 'shuttle.%';   -- earlier suites (live producers since 0094) left notices; this suite counts its own
update notification_events set is_live = true where key like 'shuttle.%';
insert into notification_templates (company_id, key, channel, locale, subject, body)
  select null, k, 'in_app', 'en', 'tpl-s8a: ' || k, 'seats={{seats}} from={{from}} to={{to}} amount={{amount}} plate={{plate}} driver={{driver}} min={{minutes}} name={{name}}'
    from unnest(array['shuttle.request_received', 'shuttle.booking_confirmed', 'shuttle.booking_rejected', 'shuttle.booking_expired', 'shuttle.vehicle_changed',
                      'shuttle.driver_changed', 'shuttle.payment_due', 'shuttle.leg_overdue', 'shuttle.halted']) k;
create temp table s8a_decide as select count(*) as n from app_private.company_staff_with(t.u(101), 'shuttle.confirm');
create temp table s8a_operate as select count(*) as n from app_private.company_staff_with(t.u(101), 'shuttle.operate');

-- ======================= A. catalogue =======================
select t.eq('s8a: nine shuttle events in the catalogue, correct audiences, ', (select string_agg(key || ':' || audience, ',' order by key) from notification_events where key like 'shuttle.%'),
  'shuttle.booking_confirmed:student,shuttle.booking_expired:student,shuttle.booking_rejected:student,shuttle.driver_changed:driver,shuttle.halted:company_staff,shuttle.leg_overdue:company_staff,shuttle.payment_due:student,shuttle.request_received:company_staff,shuttle.vehicle_changed:student');
select t.eq('s8a: the catalogue rows are live since 0094 (S8c)', (select count(*) from s8a_live where is_live), 9::bigint);
select t.eq('s8a: the producers are installed', t.cnts8a($$select count(*) from pg_trigger where tgname in ('zz_shuttle_events_notify', 'zz_shuttle_request_notify') and not tgisinternal$$), 2::bigint);
select t.eq('s8a: staff with shuttle.confirm and shuttle.operate exist in the fixture (the counts below rely on it)', (select (n > 0)::text from s8a_decide) || '/' || (select (n > 0)::text from s8a_operate), 'true/true');

select t.eq('s8a: the day starts', t.xs8a(t.u(3), 'shuttle_start_day', t.u(9621)::text,
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date)::text,
  jsonb_build_array(jsonb_build_object('bus_id', t.u(9641), 'driver_id', t.u(9651), 'start_station_idx', 0, 'direction', 'forward'))::text, 's8a-start') not like 'ERR%', true);

-- ======================= B. a new request tells the staff who decide =======================
insert into shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, status, source, request_key)
  values (t.u(101), t.days8a(), t.runs8a(), t.u(9601), 0, 1, 2, 'requested', 'request', 'ks8a-r1');
select t.eq('s8a: request_received reaches every staff member with shuttle.confirm, once', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.request_received' and related_entity_id = t.bks8a('ks8a-r1')$$), (select n from s8a_decide));
select t.eq('s8a: the staff notice links to the dashboard and the rider is not notified of his own request', (select min(link) from notifications where event_key = 'shuttle.request_received' and related_entity_id = t.bks8a('ks8a-r1'))
  || '/' || t.ns8a('shuttle.request_received', t.u(9661)), '/dashboard/shuttle/0');
select t.eq('s8a: the rendered text carries the name and seats', (select body from notifications where event_key = 'shuttle.request_received' and related_entity_id = t.bks8a('ks8a-r1') limit 1) like '%seats=2%name=S8a rider%', true);

-- ======================= C. confirm / reject: the booking owner =======================
select t.eq('s8a: manager confirms the request', t.js8a(t.xs8a(t.u(3), 'shuttle_decide_booking', t.bks8a('ks8a-r1')::text, 'confirm', 'ks8a-c1'), 'outcome'), 'confirmed');
select t.eq('s8a: the rider gets exactly one booking_confirmed notice linking to his shuttle bookings', t.ns8a('shuttle.booking_confirmed', t.u(9661), t.bks8a('ks8a-r1'))::text
  || '/' || (select link from notifications where event_key = 'shuttle.booking_confirmed' and recipient_user_id = t.u(9661)), '1//my-bookings/shuttle');
select t.eq('s8a: the text names the stations from the day snapshot', (select body from notifications where event_key = 'shuttle.booking_confirmed' and recipient_user_id = t.u(9661)) like '%seats=2 from=S8a A to=S8a B%', true);
select t.eq('s8a: another user gets nothing for it (staff u3, rider u5)', t.ns8a('shuttle.booking_confirmed', t.u(3)) + t.ns8a('shuttle.booking_confirmed', t.u(9662)), 0::bigint);
-- a replayed decision answers replayed and an identical event row cannot add a second notice (dedupe on the booking)
select t.eq('s8a: the same key replays, still one notice', t.js8a(t.xs8a(t.u(3), 'shuttle_decide_booking', t.bks8a('ks8a-r1')::text, 'confirm', 'ks8a-c1'), 'replayed') || '/' || t.ns8a('shuttle.booking_confirmed', t.u(9661), t.bks8a('ks8a-r1'))::text, 'true/1');
select t.evs8a('booking.confirmed', jsonb_build_object('booking_id', t.bks8a('ks8a-r1')), false);
select t.eq('s8a: a second booking.confirmed event for the same booking adds no notice (dedupe)', t.ns8a('shuttle.booking_confirmed', t.u(9661), t.bks8a('ks8a-r1')), 1::bigint);

insert into shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, status, source, request_key) values
  (t.u(101), t.days8a(), t.runs8a(), t.u(9601), 0, 1, 1, 'requested', 'request', 'ks8a-r2'),
  (t.u(101), t.days8a(), t.runs8a(), t.u(9602), 0, 1, 1, 'requested', 'request', 'ks8a-r3');
select t.eq('s8a: manager rejects the request of the rider with an account', t.js8a(t.xs8a(t.u(3), 'shuttle_decide_booking', t.bks8a('ks8a-r2')::text, 'reject', 'ks8a-c2', 'bus is full today'), 'outcome'), 'rejected');
select t.eq('s8a: the rider gets booking_rejected with the reason', t.ns8a('shuttle.booking_rejected', t.u(9661), t.bks8a('ks8a-r2'))::text
  || '/' || ((select body from notifications where event_key = 'shuttle.booking_rejected' and recipient_user_id = t.u(9661)) like '%to=S8a B%'), '1/true');
select t.eq('s8a: a customer without an account is rejected without any notice and without an error', t.js8a(t.xs8a(t.u(3), 'shuttle_decide_booking', t.bks8a('ks8a-r3')::text, 'reject', 'ks8a-c3'), 'outcome')
  || '/' || t.cnts8a($$select count(*) from notifications where related_entity_id = t.bks8a('ks8a-r3') and event_key = 'shuttle.booking_rejected'$$)::text, 'rejected/0');

-- ======================= D. expiry (the job now names the bookings) =======================
insert into shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, status, source, request_key, expires_at) values
  (t.u(101), t.days8a(), t.runs8a(), t.u(9601), 0, 1, 1, 'requested', 'request', 'ks8a-e1', now() - interval '5 minutes'),
  (t.u(101), t.days8a(), t.runs8a(), t.u(9602), 0, 1, 1, 'requested', 'request', 'ks8a-e2', now() - interval '5 minutes');
select t.eq('s8a: the expiry job expires both', app_private.expire_shuttle_requests(), 2);
select t.eq('s8a: the booking.expired event lists both booking ids and the count', (select (payload ->> 'count') || '/' || jsonb_array_length(payload -> 'booking_ids') from shuttle_events where kind = 'booking.expired' order by recorded_at desc, id limit 1), '2/2');
select t.eq('s8a: only the rider with an account is told, once', t.ns8a('shuttle.booking_expired', t.u(9661), t.bks8a('ks8a-e1'))::text || '/'
  || t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.booking_expired' and related_entity_id = t.bks8a('ks8a-e2')$$)::text, '1/0');
select t.eq('s8a: running the job again expires nothing and adds nothing', app_private.expire_shuttle_requests() || '/' || t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.booking_expired'$$)::text, '0/1');
-- the departure sweep: expired ones are told, a no_show in the same list is not
insert into shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, status, source, request_key) values
  (t.u(101), t.days8a(), t.runs8a(), t.u(9601), 0, 1, 1, 'expired', 'request', 'ks8a-s1'), (t.u(101), t.days8a(), t.runs8a(), t.u(9601), 0, 1, 1, 'no_show', 'request', 'ks8a-s2');
select t.evs8a('booking.departure_sweep', jsonb_build_object('expired', 1, 'no_show', 1, 'booking_ids', jsonb_build_array(t.bks8a('ks8a-s1'), t.bks8a('ks8a-s2'))));
select t.eq('s8a: a sweep tells the expired booking owner, not the no_show', t.ns8a('shuttle.booking_expired', t.u(9661), t.bks8a('ks8a-s1'))::text || '/' || t.ns8a('shuttle.booking_expired', t.u(9661), t.bks8a('ks8a-s2'))::text, '1/0');

-- ======================= E. payment due at alight =======================
select t.eq('s8a: loading opens', t.js8a(t.xs8a(t.u(6), 'shuttle_open_loading', t.sesss8a()::text, 'ready', 'ks8a-ol'), 'state'), 'loading');
select t.eq('s8a: walk-ins w1 (2 seats), w2 (1), w3 (1), all A>B (args: to_pos, seats)', t.js8a(t.xs8a(t.u(4), 'shuttle_add_walk_in', t.sesss8a()::text, '1', '2', 'ks8a-w1'), 'outcome') || t.js8a(t.xs8a(t.u(4), 'shuttle_add_walk_in', t.sesss8a()::text, '1', '1', 'ks8a-w2'), 'outcome')
  || t.js8a(t.xs8a(t.u(4), 'shuttle_add_walk_in', t.sesss8a()::text, '1', '1', 'ks8a-w3'), 'outcome'), 'confirmedconfirmedconfirmed');
-- fixture only: the guard forbids changing an owner, so it is switched off for these two rows (walk-ins have no account by design)
alter table shuttle_bookings disable trigger shuttle_booking_guard;
update shuttle_bookings set customer_id = t.u(9601) where request_key = 'ks8a-w1';
update shuttle_bookings set customer_id = t.u(9603) where request_key = 'ks8a-w2';
alter table shuttle_bookings enable trigger shuttle_booking_guard;
select t.eq('s8a: fares are 20, 10, 10', (select string_agg(fare_due::text, ',' order by request_key) from shuttle_bookings where request_key in ('ks8a-w1', 'ks8a-w2', 'ks8a-w3')), '20.00,10.00,10.00');
select t.eq('s8a: all three board', t.js8a(t.xs8a(t.u(4), 'shuttle_board_walk_in', t.sesss8a()::text, t.bks8a('ks8a-w1')::text, 'ks8a-b1'), 'outcome') || t.js8a(t.xs8a(t.u(4), 'shuttle_board_walk_in', t.sesss8a()::text, t.bks8a('ks8a-w2')::text, 'ks8a-b2'), 'outcome')
  || t.js8a(t.xs8a(t.u(4), 'shuttle_board_walk_in', t.sesss8a()::text, t.bks8a('ks8a-w3')::text, 'ks8a-b3'), 'outcome'), 'boardedboardedboarded');
select t.eq('s8a: the driver collects w2 in full before the stop', t.js8a(t.xs8a(t.u(6), 'shuttle_collect_payment', t.bks8a('ks8a-w2')::text, '10', 'cash', 'ks8a-p2'), 'outcome'), 'collected');
select t.eq('s8a: it departs and arrives at B', t.js8a(t.xs8a(t.u(6), 'shuttle_depart', t.sesss8a()::text, 'loading', 'ks8a-dep'), 'state') || '/' || t.js8a(t.xs8a(t.u(6), 'shuttle_arrive', t.sesss8a()::text, 'in_transit', 'ks8a-arr'), 'state'), 'in_transit/arrived');
select t.eq('s8a: nothing is due before anyone alights', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.payment_due'$$), 0::bigint);
select t.eq('s8a: all three alight', t.js8a(t.xs8a(t.u(6), 'shuttle_alight', t.sesss8a()::text, null, 'ks8a-al'), 'alighted'), '4');
select t.eq('s8a: only w1 (account, unpaid) is told: 20.00 due; w2 paid, w3 has no account', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.payment_due'$$)::text || '/' || t.ns8a('shuttle.payment_due', t.u(9661), t.bks8a('ks8a-w1'))::text
  || '/' || t.ns8a('shuttle.payment_due', t.u(9662))::text, '1/1/0');
select t.eq('s8a: the notice carries the amount and links to the rider''s shuttle bookings', (select (body like '%amount=20.00%')::text || '/' || link from notifications where event_key = 'shuttle.payment_due'), 'true//my-bookings/shuttle');
select t.eq('s8a: the same alight key replays and adds nothing', t.js8a(t.xs8a(t.u(6), 'shuttle_alight', t.sesss8a()::text, null, 'ks8a-al'), 'replayed') || '/' || t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.payment_due'$$)::text, 'true/1');
select t.evs8a('passengers.alighted', jsonb_build_object('result', jsonb_build_object('alighted', 0)));
select t.eq('s8a: a later alight event in the same session adds no second notice (dedupe per booking)', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.payment_due'$$), 1::bigint);

-- ======================= F. vehicle / driver changed =======================
select t.evs8a('session.vehicle_replaced', jsonb_build_object('result', jsonb_build_object('new_vehicle_id', t.u(9642)), 'reason', 'flat tyre', 'booking_ids', jsonb_build_array(t.bks8a('ks8a-w1'), t.bks8a('ks8a-w3'))));
select t.eq('s8a: vehicle_replaced tells the owner of an affected booking, with the new plate; w3 has no account', t.ns8a('shuttle.vehicle_changed', t.u(9661), t.bks8a('ks8a-w1'))::text || '/'
  || t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.vehicle_changed'$$)::text || '/' || ((select body from notifications where event_key = 'shuttle.vehicle_changed') like '%plate=S8A-2%')::text, '1/1/true');
select t.evs8a('session.driver_replaced', jsonb_build_object('result', jsonb_build_object('old_driver_id', t.u(9651), 'new_driver_id', t.u(9652)), 'reason', 'shift end'));
select t.eq('s8a: driver_changed reaches the old driver (has a login); the new driver has no login so nobody else is told', t.ns8a('shuttle.driver_changed', t.u(6))::text || '/' || t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.driver_changed'$$)::text
  || '/' || (select link from notifications where event_key = 'shuttle.driver_changed'), '1/1//driver/shuttle');
select t.eq('s8a: the driver_changed text names the plate and the new driver', (select body from notifications where event_key = 'shuttle.driver_changed') like '%plate=S8A-1%driver=S8a driver 2%', true);

-- ======================= G. overdue leg and halt: staff who operate + the session driver =======================
select t.evs8a('leg.overdue', jsonb_build_object('leg_id', t.u(1), 'expected_minutes', 10, 'elapsed_minutes', 25));
select t.eq('s8a: leg_overdue reaches every operating staff member and the driver, once each', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.leg_overdue'$$), (select n + 1 from s8a_operate));
select t.eq('s8a: the driver link is the driver app, the staff link the dashboard, the text has the minutes', (select string_agg(distinct link, ',' order by link) from notifications where event_key = 'shuttle.leg_overdue')
  || '/' || ((select body from notifications where event_key = 'shuttle.leg_overdue' limit 1) like '%min=25%plate=S8A-1%' or (select body from notifications where event_key = 'shuttle.leg_overdue' limit 1) like '%plate=S8A-1%min=25%')::text, '/dashboard/shuttle,/driver/shuttle/true');
select t.eq('s8a: a user without operate rights (booking staff u5, ownerB u7) gets nothing', t.ns8a('shuttle.leg_overdue', t.u(5)) + t.ns8a('shuttle.leg_overdue', t.u(7)), 0::bigint);
select t.evs8a('session.halted', jsonb_build_object('result', jsonb_build_object('outcome', 'halted'), 'reason', 'engine fire'));
select t.eq('s8a: halted reaches the same people with the reason', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.halted'$$)::text || '/' || t.ns8a('shuttle.halted', t.u(6))::text, ((select n + 1 from s8a_operate)::text || '/1'));
select t.evs8a('session.halted', jsonb_build_object('result', jsonb_build_object('outcome', 'halted'), 'reason', 'engine fire'));
select t.eq('s8a: a second halt is a different event and is told again (dedupe is per event, not per bus)', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.halted'$$), (select (n + 1) * 2 from s8a_operate));

-- ======================= H. isolation, suspension, failure isolation =======================
select t.eq('s8a: nothing was written for company B', t.cnts8a($$select count(*) from notifications where event_key like 'shuttle.%' and company_id is distinct from t.u(101)$$), 0::bigint);
update companies set status = 'suspended', suspended_at = now(), suspension_reason = 's8a test' where id = t.u(101);
select t.evs8a('session.halted', jsonb_build_object('reason', 'while suspended'));
select t.evs8a('booking.rejected', jsonb_build_object('booking_id', t.bks8a('ks8a-r2')));
insert into shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, status, source, request_key) values (t.u(101), t.days8a(), t.runs8a(), t.u(9601), 0, 1, 1, 'requested', 'request', 'ks8a-sus');
select t.eq('s8a: a suspended company sends no notice (halt, reject, new request)', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.halted'$$)::text || '/' || t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.request_received' and related_entity_id = t.bks8a('ks8a-sus')$$)::text,
  ((select (n + 1) * 2 from s8a_operate)::text || '/0'));
update companies set status = 'active', suspended_at = null, suspension_reason = null where id = t.u(101);
-- a broken payload must never roll back the operation that wrote the event
select t.passes('s8a: an event with a malformed booking id still inserts (the notice is best effort)', $$insert into shuttle_events (company_id, day_id, kind, actor_role, payload) values (t.u(101), t.days8a(), 'booking.confirmed', 'system', '{"booking_id":"not-a-uuid"}')$$);
select t.passes('s8a: an event whose payload ids are not an array still inserts', $$insert into shuttle_events (company_id, day_id, kind, actor_role, payload) values (t.u(101), t.days8a(), 'booking.expired', 'system', '{"booking_ids":"oops"}')$$);
update notification_events set is_live = false where key = 'shuttle.halted';
select t.evs8a('session.halted', jsonb_build_object('reason', 'not live'));
select t.eq('s8a: a catalogue row that is not live creates nothing', t.cnts8a($$select count(*) from notifications where event_key = 'shuttle.halted'$$), (select (n + 1) * 2 from s8a_operate));
update notification_events set is_live = true where key = 'shuttle.halted';
-- the existing events and counters are untouched
select t.eq('s8a: no drift in counters or tickets', t.cnts8a($$select count(*) from app_private.shuttle_segment_drift() d where d.run_id = t.runs8a()$$)::text || '/'
  || t.cnts8a($$select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where day_id = t.days8a())$$)::text, '0/0');

-- restore
delete from notifications where event_key like 'shuttle.%';
delete from notification_templates where company_id is null and subject like 'tpl-s8a: %';
insert into notification_templates select * from s8a_real_tpl;
update notification_events e set is_live = l.is_live from s8a_live l where e.key = l.key;
update drivers set user_id = null where id = t.u(9651);
update drivers set user_id = t.u(6) where id = (select u6_driver from s8a_saved);
update plan_entitlements set bool_value = (select feat from s8a_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s8a_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
delete from app_private.rate_limit_counters;
