-- 105: bags, passenger side (0115). Requires 01 fixtures + 05 + 08 (A u(101) published; route u(201); bus u(221); driver u(231)).
select t.as_admin();
delete from t.results where name like 's105: %';
insert into auth.users (id, email) values (t.u(105001), 's105@test.dev') on conflict do nothing;
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) values
  (t.u(105101), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1051 days', now() + interval '1051 days 2 hours', 40, 10, 'scheduled', 3, 2, true, 25),
  (t.u(105102), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1052 days', now() + interval '1052 days 2 hours', 40, 10, 'scheduled', 0, 0, false, null);

select t.as_anon();
select t.eq('s105: anon reads bag info of a public trip', (select max_bags_per_passenger || ':' || bags_left || ':' || bag_only_enabled from public.public_trip_bag_info(array[t.u(105101)])), '2:3:true');
select t.eq('s105: a draft or unknown trip returns nothing', (select count(*) from public.public_trip_bag_info(array[t.u(802), gen_random_uuid()])), 0::bigint);
select t.eq('s105: anon cannot book', left(t.err_of(format($$select public.create_my_booking(%L, 1, 'x', '+201000000555', p_bags => 1)$$, t.u(105101))), 5), '42501');

select t.as_user(t.u(105001));
select t.eq('s105: booking with 2 bags is stored', (public.create_my_booking(t.u(105101), 1, 'Bag rider', '+201000105001', p_idempotency_key => 's105-a', p_bags => 2))->>'status', 'confirmed');
select t.eq('s105: bags_left drops', (select bags_left from public.public_trip_bag_info(array[t.u(105101)])), 1);
select t.eq('s105: over the per-passenger limit is refused', left(t.err_of(format($$select public.create_my_booking(%L, 1, 'Bag rider', '+201000105001', p_idempotency_key => 's105-b', p_bags => 3)$$, t.u(105101))), 5), 'P0001');
select t.eq('s105: over the remaining space is refused', left(t.err_of(format($$select public.create_my_booking(%L, 2, 'Bag rider', '+201000105001', p_idempotency_key => 's105-c', p_bags => 2)$$, t.u(105101))), 5), 'P0001');
select t.eq('s105: bags on a trip with no bag capacity are refused', left(t.err_of(format($$select public.create_my_booking(%L, 1, 'Bag rider', '+201000105001', p_idempotency_key => 's105-d', p_bags => 1)$$, t.u(105102))), 5), 'P0001');
select t.eq('s105: negative bags are refused', left(t.err_of(format($$select public.create_my_booking(%L, 1, 'Bag rider', '+201000105001', p_idempotency_key => 's105-e', p_bags => -1)$$, t.u(105101))), 5), '22023');
select t.eq('s105: no bags still books on a trip without bag capacity', (public.create_my_booking(t.u(105102), 1, 'Bag rider', '+201000105001', p_idempotency_key => 's105-f'))->>'status', 'confirmed');
select t.eq('s105: replay of the same key returns the same booking', (public.create_my_booking(t.u(105101), 1, 'Bag rider', '+201000105001', p_idempotency_key => 's105-a', p_bags => 2))->>'idempotent_replay', 'true');
select t.as_admin();
