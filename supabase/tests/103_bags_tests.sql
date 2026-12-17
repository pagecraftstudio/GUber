-- 103: bags (0113). Requires 01 fixtures (A = u(101) with owner u(2), B = u(102) with owner u(7), bus u(221), driver u(231)).
select t.as_admin();
delete from t.results where name like 's103: %';
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(103001), t.u(101), 'S103 route', 'Fayoum', 'Cairo');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(103011), t.u(101), t.u(103001), 'S103 a', 1, 'pickup'), (t.u(103012), t.u(101), t.u(103001), 'S103 b', 2, 'dropoff');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status,
                   bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) values
  (t.u(103101), t.u(101), t.u(103001), t.u(221), t.u(231), now() + interval '1031 days', now() + interval '1031 days 2 hours', 40, 10, 'scheduled', 4, 2, true, 15),
  (t.u(103102), t.u(101), t.u(103001), t.u(221), t.u(231), now() + interval '1032 days', now() + interval '1032 days 2 hours', 40, 10, 'scheduled', 0, 0, false, null);
insert into customers (id, company_id, full_name, phone) values (t.u(103021), t.u(101), 'S103 rider', '+201001110301');

select t.raises('s103: bag-only needs a price', $$update trips set bag_only_enabled = true, bag_only_price = null where id = t.u(103102)$$, '23514');
select t.passes('s103: booking with no bags is never checked (zero-capacity trip)',
  $$insert into bookings (id, company_id, reference, trip_id, customer_id, seats_count, unit_price, total_amount, currency, status, source)
    values (t.u(103031), t.u(101), 'S103-0', t.u(103102), t.u(103021), 1, 40, 40, 'EGP', 'confirmed', 'staff')$$);
select t.raises('s103: bags blocked when the trip has no bag capacity',
  $$insert into bookings (company_id, reference, trip_id, customer_id, seats_count, bags_count, unit_price, total_amount, currency, status, source)
    values (t.u(101), 'S103-1', t.u(103102), t.u(103021), 1, 1, 40, 40, 'EGP', 'confirmed', 'staff')$$, 'P0001');
select t.raises('s103: more bags than the per-passenger max',
  $$insert into bookings (company_id, reference, trip_id, customer_id, seats_count, bags_count, unit_price, total_amount, currency, status, source)
    values (t.u(101), 'S103-2', t.u(103101), t.u(103021), 1, 3, 40, 40, 'EGP', 'confirmed', 'staff')$$, 'P0001');
select t.passes('s103: two seats may bring 2 bags each',
  $$insert into bookings (id, company_id, reference, trip_id, customer_id, seats_count, bags_count, unit_price, total_amount, currency, status, source)
    values (t.u(103032), t.u(101), 'S103-3', t.u(103101), t.u(103021), 2, 4, 40, 80, 'EGP', 'confirmed', 'staff')$$);

select t.raises('s103: bag-only blocked when the trip does not offer it',
  $$insert into bag_shipments (company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone, pickup_stop_id, dropoff_stop_id)
    values (t.u(101), t.u(103102), t.u(103021), 1, 15, 15, 'EGP', 's', '+201001110301', 'r', '+201001110302', t.u(103011), t.u(103012))$$, 'P0001');
select t.raises('s103: shipment refused when passenger bags already fill the capacity',
  $$insert into bag_shipments (company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone, pickup_stop_id, dropoff_stop_id)
    values (t.u(101), t.u(103101), t.u(103021), 1, 15, 15, 'EGP', 's', '+201001110301', 'r', '+201001110302', t.u(103011), t.u(103012))$$, 'P0001');
update bookings set status = 'cancelled', cancelled_at = now() where id = t.u(103032);
select t.passes('s103: shipment fits once the bags are released',
  $$insert into bag_shipments (id, company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone, pickup_stop_id, dropoff_stop_id)
    values (t.u(103041), t.u(101), t.u(103101), t.u(103021), 4, 15, 60, 'EGP', 's', '+201001110301', 'r', '+201001110302', t.u(103011), t.u(103012))$$);
select t.raises('s103: shipment total must equal bags x price',
  $$update bag_shipments set total_amount = 1 where id = t.u(103041)$$, '23514');
select t.raises('s103: receiver phone must be E.164',
  $$update bag_shipments set receiver_phone = '0100' where id = t.u(103041)$$, '23514');

-- tenant isolation and no client writes
select t.as_user(t.u(2));
select t.eq('s103: A owner sees A shipments', t.rows('select 1 from bag_shipments'), 1::bigint);
select t.raises('s103: no direct insert by staff', $$insert into bag_shipments (company_id) values (t.u(101))$$, '42501');
select t.raises('s103: no direct update by staff', $$update bag_shipments set status = 'confirmed'$$, '42501');
select t.as_user(t.u(7));
select t.eq('s103: B owner cannot see A shipments', t.rows('select 1 from bag_shipments'), 0::bigint);
select t.as_anon();
select t.raises('s103: anon cannot read shipments', $$select 1 from bag_shipments$$, '42501');
select t.as_admin();
