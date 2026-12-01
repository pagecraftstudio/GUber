-- 81: Continuous Shuttle S6a (migration 0087): pass entitlements, boarding by MASAR, restore on void. Harness style.
-- Users: u(3) managerA, u(5) booking staff, u(6) driver of bus 8841, u(7) ownerB, u(8) and u(4) are the two students.
-- Own fixtures (ids 88xx): route 8801 (3 stations), service 8821 (outbound = forward), bus 8841 cap 3 (forward = OUTBOUND, driver user u6), bus 8842 cap 1 (backward = RETURN, driver without user).
select t.as_admin();
delete from t.results where name like 's6a: %';
create temp table s6a_saved as select
  (select bool_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'feature_shuttle_ops') as feat,
  (select int_value from plan_entitlements where plan_id = (select id from plans where code = 'professional') and key = 'max_shuttle_vehicles') as vmax,
  (select id from drivers where user_id = t.u(6) limit 1) as u6_driver;
update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = 60 where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
update drivers set user_id = null where user_id = t.u(6);
-- a plan is purchasable only for a published website with booking on; the two students need a phone on their profile
update company_settings set booking_enabled = true where company_id = t.u(101);
insert into website_settings (company_id, is_published) values (t.u(101), true) on conflict (company_id) do update set is_published = true;
update profiles set phone = '+201000088008' where id = t.u(8);
update profiles set phone = '+201000088004' where id = t.u(4);

create or replace function t.rl88() returns void language sql security definer as $$ delete from app_private.rate_limit_counters $$;
create or replace function t.msg88(stmt text) returns text language plpgsql as $$ begin execute stmt; return 'no error'; exception when others then return sqlstate || ':' || sqlerrm; end $$;
create or replace function t.sess88(b int) returns uuid language sql security definer as $$ select id from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.pos88(b int) returns int language sql security definer as $$ select station_idx from public.shuttle_vehicle_sessions where vehicle_id = t.u(b) order by created_at desc limit 1 $$;
create or replace function t.mid88(u int) returns text language sql security definer as $$ select masar_id from public.profiles where id = t.u(u) $$;
create or replace function t.ent88(sub uuid, dir text) returns text language sql security definer as $$ select status from public.shuttle_entitlements where subscription_id = sub and direction = dir $$;
create or replace function t.sub88(u int) returns uuid language sql security definer as $$ select id from public.route_subscriptions where user_id = t.u(u) and plan_id = (select id from public.route_plans where model = 'shuttle_pair' and company_id = t.u(101) order by created_at desc limit 1) $$;
create or replace function t.plan88() returns uuid language sql security definer as $$ select id from public.route_plans where name = 'S6a Pass' $$;
grant execute on function t.plan88(), t.rl88(), t.msg88(text), t.sess88(int), t.pos88(int), t.mid88(int), t.ent88(uuid, text), t.sub88(int) to authenticated, anon;

insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(8801), t.u(101), 'S6a route', 'Campus', 'Port');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(8811), t.u(101), t.u(8801), 'S6a A', 1, 'both'), (t.u(8812), t.u(101), t.u(8801), 'S6a B', 2, 'both'), (t.u(8813), t.u(101), t.u(8801), 'S6a C', 3, 'both');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, hub_stop_id, allow_walk_in) values (t.u(8821), t.u(101), t.u(8801), 'S6a Shuttle', 'forward', true, t.u(8811), false);
insert into buses (id, company_id, plate_number, capacity, status) values (t.u(8841), t.u(101), 'S6A-1', 3, 'active'), (t.u(8842), t.u(101), 'S6A-2', 1, 'active');
insert into drivers (id, company_id, user_id, full_name, phone, status) values
  (t.u(8851), t.u(101), t.u(6), 'S6a driver 1', '+201000088051', 'active'), (t.u(8852), t.u(101), null, 'S6a driver 2', '+201000088052', 'active');

-- ======================= THE PLAN =======================
select t.as_user(t.u(5));
select t.eq('s6a: booking staff cannot create a shuttle plan (P0002)', substr(t.msg88($$select public.shuttle_create_plan(t.u(8821), 'x', 100, 'duration', 1)$$), 1, 6), 'P0002:');
select t.as_user(t.u(7));
select t.eq('s6a: company B owner cannot create a plan on company A''s service (P0002)', substr(t.msg88($$select public.shuttle_create_plan(t.u(8821), 'x', 100, 'duration', 1)$$), 1, 6), 'P0002:');
select t.as_user(t.u(3));
select t.passes('s6a: manager creates a shuttle pass plan', $$select public.shuttle_create_plan(t.u(8821), 'S6a Pass', 500, 'duration', 3)$$);
select t.as_admin();
select t.eq('s6a: the plan is model shuttle_pair on the service''s route', (select model || '/' || (route_id = t.u(8801))::text from route_plans where name = 'S6a Pass'), 'shuttle_pair/true');

-- ======================= GRANT AT APPROVAL =======================
select t.as_user(t.u(8));
select t.passes('s6a: student 1 requests the pass', $$select public.request_route_subscription(t.plan88())$$);
select t.as_user(t.u(4));
select t.passes('s6a: student 2 requests the pass', $$select public.request_route_subscription(t.plan88())$$);
select t.as_admin();
select t.eq('s6a: a pending pass has no entitlements', (select count(*) from shuttle_entitlements)::text, '0');
select t.as_user(t.u(3));
select t.passes('s6a: manager approves student 1', $$select public.decide_route_subscription(t.sub88(8), true)$$);
select t.passes('s6a: manager approves student 2', $$select public.decide_route_subscription(t.sub88(4), true)$$);
select t.as_admin();
select t.eq('s6a: approval grants exactly one outbound and one return, both available', (select string_agg(direction || ':' || status, ',' order by direction) from shuttle_entitlements where subscription_id = t.sub88(8)), 'outbound:available,return:available');
select t.eq('s6a: two granted events per pass', (select count(*) from shuttle_entitlement_events e join shuttle_entitlements n on n.id = e.entitlement_id where n.subscription_id = t.sub88(8) and e.kind = 'granted')::text, '2');
select t.eq('s6a: a daily_pair plan grants nothing (count unchanged: 4 rows for 2 passes)', (select count(*) from shuttle_entitlements)::text, '4');

-- ======================= START THE DAY =======================
select t.as_user(t.u(3)); select t.rl88();
select t.passes('s6a: manager starts the day (outbound bus + return bus)', $$select public.shuttle_start_day(t.u(8821),
  (select (now() at time zone coalesce((select timezone from public.company_settings where company_id = t.u(101)), 'UTC'))::date),
  jsonb_build_array(jsonb_build_object('bus_id', t.u(8841), 'driver_id', t.u(8851), 'start_station_idx', 0, 'direction', 'forward'),
                    jsonb_build_object('bus_id', t.u(8842), 'driver_id', t.u(8852), 'start_station_idx', 2, 'direction', 'backward')), 's6a-start')$$);

-- ======================= BOARD BY MASAR =======================
select t.as_user(t.u(6)); select t.rl88();
select t.eq('s6a: before loading the answer is not_loading', public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 1, 's6a-b0') ->> 'outcome', 'not_loading');
select t.passes('s6a: driver opens loading', $$select public.shuttle_open_loading(t.sess88(8841), 'ready', 's6a-ol1')$$);
select t.eq('s6a: an unregistered MASAR id is unknown_id', public.shuttle_board_masar(t.sess88(8841), 'MSR-2222-2222', 1, 's6a-b1') ->> 'outcome', 'unknown_id');
select t.eq('s6a: a registered user without a pass is no_subscription', public.shuttle_board_masar(t.sess88(8841), t.mid88(5), 1, 's6a-b2') ->> 'outcome', 'no_subscription');
select t.eq('s6a: garbage is refused (P0002)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8841), 'hello', 1, 's6a-b3')$$), 1, 6), 'P0002:');
select t.eq('s6a: a destination behind the bus is refused (22023)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 0, 's6a-b4')$$), 1, 6), '22023:');
select t.eq('s6a: the refusals created no booking and consumed nothing', (select count(*) from shuttle_bookings where payment_mode = 'subscription')::text || '/' || (select count(*) from shuttle_entitlements where status = 'consumed')::text, '0/0');

select t.eq('s6a: student 1 boards: outcome, direction, name', (select (r ->> 'outcome') || '/' || (r ->> 'direction') || '/' || (r ->> 'passenger') || '/' || (r ->> 'verified')
  from (select public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 2, 's6a-b5') r) x), 'boarded/outbound/u8/false');
select t.as_admin();
select t.eq('s6a: one 1-seat confirmed-then-boarded pass booking with the subscription', (select status || '/' || seats || '/' || payment_mode || '/' || (subscription_id = t.sub88(8))::text || '/' || source from shuttle_bookings where payment_mode = 'subscription'), 'boarded/1/subscription/true/staff');
select t.eq('s6a: the OUTBOUND entitlement is consumed by that boarding, return untouched', t.ent88(t.sub88(8), 'outbound') || '/' || t.ent88(t.sub88(8), 'return'), 'consumed/available');
select t.eq('s6a: consumed_by is the boarding row and the boarding is via masar', (select (n.consumed_by_boarding_id = b.id)::text || '/' || b.via from shuttle_entitlements n join shuttle_boardings b on b.id = n.consumed_by_boarding_id where n.subscription_id = t.sub88(8) and n.direction = 'outbound'), 'true/masar');
select t.eq('s6a: a consumed event exists', (select count(*) from shuttle_entitlement_events where kind = 'consumed')::text, '1');
select t.eq('s6a: the capacity engine counted the seat (both segments)', (select string_agg(confirmed_seats::text, ',' order by seg_idx) from shuttle_run_segments where run_id = (select current_run_id from shuttle_vehicle_sessions where id = t.sess88(8841)) and seg_idx < 3), '1,1');

select t.as_user(t.u(6)); select t.rl88();
select t.eq('s6a: scanning the same student again (new key) is already_boarded', public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 2, 's6a-b6') ->> 'outcome', 'already_boarded');
select t.eq('s6a: the same key replays the first answer', (select (r ->> 'outcome') || '/' || (r ->> 'replayed') from (select public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 2, 's6a-b5') r) x), 'boarded/true');
select t.eq('s6a: the same key for a different code is refused (22023)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8841), t.mid88(4), 2, 's6a-b5')$$), 1, 6), '22023:');
select t.as_admin();
select t.eq('s6a: still one pass booking and one consumed entitlement', (select count(*) from shuttle_bookings where payment_mode = 'subscription')::text || '/' || (select count(*) from shuttle_entitlements where status = 'consumed')::text, '1/1');

-- ======================= VOID RESTORES THE RIDE =======================
select t.as_user(t.u(3)); select t.rl88();
select t.passes('s6a: manager voids the boarding', $$select public.shuttle_void_boarding((select bd.id from public.shuttle_boardings bd join public.shuttle_bookings b on b.id = bd.booking_id where b.payment_mode = 'subscription' and b.subscription_id = t.sub88(8)), 'wrong student', 's6a-void1')$$);
select t.as_admin();
select t.eq('s6a: the outbound entitlement is available again, one restored event', t.ent88(t.sub88(8), 'outbound') || '/' || (select count(*) from shuttle_entitlement_events where kind = 'restored')::text, 'available/1');
select t.as_user(t.u(6)); select t.rl88();
select t.eq('s6a: the student boards again and consumes it again', public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 2, 's6a-b7') ->> 'outcome', 'boarded');
select t.as_admin();
select t.eq('s6a: consumed once more (the voided boarding row is history)', t.ent88(t.sub88(8), 'outbound'), 'consumed');

-- ======================= RETURN DIRECTION, CAPACITY, NO ENTITLEMENT =======================
select t.as_user(t.u(3)); select t.rl88();
select t.passes('s6a: manager opens loading on the return bus', $$select public.shuttle_open_loading(t.sess88(8842), 'ready', 's6a-ol2')$$);
select t.as_user(t.u(6)); select t.rl88();
select t.eq('s6a: the driver of ANOTHER bus cannot board on this one (P0002)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8842), t.mid88(8), 1, 's6a-x1')$$), 1, 6), 'P0002:');
select t.as_user(t.u(3)); select t.rl88();
select t.eq('s6a: on the backward bus student 1 consumes the RETURN entitlement', (select (r ->> 'outcome') || '/' || (r ->> 'direction') from (select public.shuttle_board_masar(t.sess88(8842), t.mid88(8), t.pos88(8842) + 1, 's6a-b8') r) x), 'boarded/return');
select t.eq('s6a: the 1-seat bus is now full: student 2 gets no_capacity', (select (r ->> 'outcome') || '/' || (r ->> 'free_seats') from (select public.shuttle_board_masar(t.sess88(8842), t.mid88(4), t.pos88(8842) + 1, 's6a-b9') r) x), 'no_capacity/0');
select t.as_admin();
select t.eq('s6a: no_capacity consumed nothing and created no booking for student 2', t.ent88(t.sub88(4), 'return') || '/' || (select count(*) from shuttle_bookings where subscription_id = t.sub88(4))::text, 'available/0');
select t.eq('s6a: student 1 has used both rides', t.ent88(t.sub88(8), 'outbound') || '/' || t.ent88(t.sub88(8), 'return'), 'consumed/consumed');

-- student 2: the outbound ride was voided by an operator action -> no_entitlement; then expiry voids the rest; validity is read at the service date
update shuttle_entitlements set status = 'void', voided_at = now(), void_reason = 'test' where subscription_id = t.sub88(4) and direction = 'outbound';
select t.as_user(t.u(6)); select t.rl88();
select t.eq('s6a: a pass with no outbound ride left is refused with no_entitlement + the direction', (select (r ->> 'outcome') || '/' || (r ->> 'direction') from (select public.shuttle_board_masar(t.sess88(8841), t.mid88(4), 2, 's6a-b10') r) x), 'no_entitlement/outbound');
select t.as_admin();
update route_subscriptions set valid_to = (select service_date - 1 from shuttle_operating_days where service_id = t.u(8821) order by created_at desc limit 1), valid_from = (select service_date - 30 from shuttle_operating_days where service_id = t.u(8821) order by created_at desc limit 1) where id = t.sub88(4);
select t.as_user(t.u(6)); select t.rl88();
select t.eq('s6a: a pass that ended before the operating day is no_subscription', public.shuttle_board_masar(t.sess88(8841), t.mid88(4), 2, 's6a-b11') ->> 'outcome', 'no_subscription');
select t.as_admin();
update route_subscriptions set status = 'expired' where id = t.sub88(4);
select t.eq('s6a: expiry voids the unused entitlements and logs it', t.ent88(t.sub88(4), 'outbound') || '/' || t.ent88(t.sub88(4), 'return') || '/' || (select count(*) from shuttle_entitlement_events e join shuttle_entitlements n on n.id = e.entitlement_id where n.subscription_id = t.sub88(4) and e.kind = 'void')::text, 'void/void/1');

-- ======================= ISOLATION, GRANTS, INTEGRITY =======================
select t.as_user(t.u(7)); select t.rl88();
select t.eq('s6a: company B owner cannot board on company A''s session (P0002)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 2, 's6a-x2')$$), 1, 6), 'P0002:');
select t.eq('s6a: company B owner reads none of A''s entitlements or events', (select count(*) from shuttle_entitlements)::text || '/' || (select count(*) from shuttle_entitlement_events)::text, '0/0');
select t.as_user(t.u(5)); select t.rl88();
select t.eq('s6a: booking staff cannot board by MASAR (P0002)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8841), t.mid88(8), 2, 's6a-x3')$$), 1, 6), 'P0002:');
select t.as_user(t.u(3));
select t.eq('s6a: manager reads the entitlements of company A', (select count(*) from shuttle_entitlements)::text, '4');
select t.eq('s6a: a manager cannot write entitlements directly (42501)', substr(t.msg88($$update public.shuttle_entitlements set status = 'available'$$), 1, 6), '42501:');
select t.as_admin();
select t.eq('s6a: the event log is append-only', substr(t.msg88($$update public.shuttle_entitlement_events set reason = 'x'$$), 1, 5), '42501');
select t.eq('s6a: a pass booking cannot have 2 seats (23514)', substr(t.msg88($$update public.shuttle_bookings set seats = 2 where payment_mode = 'subscription'$$), 1, 6), '23514:');
select t.eq('s6a: a cash booking cannot carry a subscription (23514)', substr(t.msg88($$update public.shuttle_bookings set payment_mode = 'cash' where payment_mode = 'subscription'$$), 1, 6), '23514:');
select t.as_anon();
select t.eq('s6a: anon cannot call board_masar (42501)', substr(t.msg88($$select public.shuttle_board_masar(t.sess88(8841), 'MSR-2222-2222', 1, 'k')$$), 1, 6), '42501:');
select t.as_admin();

-- cleanup of the settings this suite changed
update drivers set user_id = null where id = t.u(8851);
update drivers set user_id = t.u(6) where id = (select u6_driver from s6a_saved);
update plan_entitlements set bool_value = (select feat from s6a_saved) where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional');
update plan_entitlements set int_value = (select vmax from s6a_saved) where key = 'max_shuttle_vehicles' and plan_id = (select id from plans where code = 'professional');
select t.rl88();

