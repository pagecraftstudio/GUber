-- 106: bag-only requests by customers (0116). Requires 01 fixtures + 05 + 08 (A u(101) published; route u(201); bus u(221); driver u(231)).
select t.as_admin();
delete from t.results where name like 's106: %';
insert into auth.users (id, email) values (t.u(106001), 's106a@test.dev'), (t.u(106002), 's106b@test.dev') on conflict do nothing;
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(106011), t.u(101), t.u(201), 'S106 pick', 90, 'pickup'), (t.u(106012), t.u(101), t.u(201), 'S106 drop', 91, 'dropoff');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) values
  (t.u(106101), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1061 days', now() + interval '1061 days 2 hours', 40, 10, 'scheduled', 5, 2, true, 25),
  (t.u(106102), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1062 days', now() + interval '1062 days 2 hours', 40, 10, 'scheduled', 5, 2, false, null);

select t.as_anon();
select t.eq('s106: anon cannot request', left(t.err_of(format($$select public.create_my_bag_shipment(%L, 1, 's', '+201000106001', 'r', '+201000106002', %L, %L)$$, t.u(106101), t.u(106011), t.u(106012))), 5), '42501');
select t.as_user(t.u(106001));
select t.eq('s106: request is pending and priced by the database (bags x 25)', (public.create_my_bag_shipment(t.u(106101), 2, 'Sender', '+201000106001', 'Receiver', '+201000106002', t.u(106011), t.u(106012), 's106-a'))->>'total_amount', '50.00');
select t.eq('s106: replay of the same key returns the same request', (public.create_my_bag_shipment(t.u(106101), 2, 'Sender', '+201000106001', 'Receiver', '+201000106002', t.u(106011), t.u(106012), 's106-a'))->>'idempotent_replay', 'true');
select t.eq('s106: still one request after the replay', (select count(*) from public.my_bag_shipments()), 1::bigint);
select t.eq('s106: trip without bag-only is refused', left(t.err_of(format($$select public.create_my_bag_shipment(%L, 1, 's', '+201000106001', 'r', '+201000106002', %L, %L, 's106-b')$$, t.u(106102), t.u(106011), t.u(106012))), 5), 'P0001');
select t.eq('s106: more bags than the space left is refused', left(t.err_of(format($$select public.create_my_bag_shipment(%L, 4, 's', '+201000106001', 'r', '+201000106002', %L, %L, 's106-c')$$, t.u(106101), t.u(106011), t.u(106012))), 5), 'P0001');
select t.eq('s106: drop-off before pickup is refused', left(t.err_of(format($$select public.create_my_bag_shipment(%L, 1, 's', '+201000106001', 'r', '+201000106002', %L, %L, 's106-d')$$, t.u(106101), t.u(106012), t.u(106011))), 5), '23514');
select t.eq('s106: bad receiver phone is refused', left(t.err_of(format($$select public.create_my_bag_shipment(%L, 1, 's', '+201000106001', 'r', '0100', %L, %L, 's106-e')$$, t.u(106101), t.u(106011), t.u(106012))), 5), '22023');
select t.eq('s106: zero bags are refused', left(t.err_of(format($$select public.create_my_bag_shipment(%L, 0, 's', '+201000106001', 'r', '+201000106002', %L, %L, 's106-f')$$, t.u(106101), t.u(106011), t.u(106012))), 5), '22023');

select t.as_user(t.u(106002));
select t.eq('s106: another user sees none', (select count(*) from public.my_bag_shipments()), 0::bigint);
select t.eq('s106: another user cannot cancel it (same error as unknown id)', left(t.err_of(format($$select public.cancel_my_bag_shipment(%L)$$, (select id from public.bag_shipments limit 1))), 5), 'P0002');
select t.as_user(t.u(106001));
select t.eq('s106: owner cancels a pending request', public.cancel_my_bag_shipment((select id from public.my_bag_shipments() limit 1)), 'cancelled');
select t.eq('s106: cancelling again is refused', left(t.err_of(format($$select public.cancel_my_bag_shipment(%L)$$, (select id from public.my_bag_shipments() limit 1))), 5), 'P0001');
select t.eq('s106: cancelling released the bag space', (select bags_left from public.public_trip_bag_info(array[t.u(106101)])), 5);
select t.as_admin();
