-- 104: bags company side (0114). Requires 01 fixtures and 103's setup is NOT assumed; own rows. A = u(101) owner u(2), booking staff u(5); B owner u(7).
select t.as_admin();
delete from t.results where name like 's104: %';
insert into routes (id, company_id, name, origin_name, destination_name, bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price)
  values (t.u(104001), t.u(101), 'S104 bags route', 'Fayoum', 'Cairo', 6, 2, true, 20);
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(104011), t.u(101), t.u(104001), 'S104 a', 1, 'pickup'), (t.u(104012), t.u(101), t.u(104001), 'S104 b', 2, 'dropoff');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(104101), t.u(101), t.u(104001), t.u(221), t.u(231), now() + interval '1041 days', now() + interval '1041 days 2 hours', 40, 10, 'scheduled');
select t.eq('s104: new trip takes the route bag settings', (select bag_capacity || ':' || max_bags_per_passenger || ':' || bag_only_enabled || ':' || bag_only_price from trips where id = t.u(104101)), '6:2:true:20.00');
update routes set bag_capacity = 1 where id = t.u(104001);
select t.eq('s104: later route changes do not touch existing trips', (select bag_capacity from trips where id = t.u(104101)), 6::smallint);
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger) values
  (t.u(104102), t.u(101), t.u(104001), t.u(221), t.u(231), now() + interval '1042 days', now() + interval '1042 days 2 hours', 40, 10, 'scheduled', 3, 1);
select t.eq('s104: explicit trip bag settings are kept', (select bag_capacity || ':' || max_bags_per_passenger from trips where id = t.u(104102)), '3:1');
insert into customers (id, company_id, full_name, phone) values (t.u(104021), t.u(101), 'S104 sender', '+201001110401');
insert into bag_shipments (id, company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone, pickup_stop_id, dropoff_stop_id)
  values (t.u(104031), t.u(101), t.u(104101), t.u(104021), 2, 20, 40, 'EGP', 's', '+201001110401', 'r', '+201001110402', t.u(104011), t.u(104012));

select t.as_user(t.u(7));
select t.raises('s104: B owner cannot change A shipment (same error as unknown id)', $$select public.set_bag_shipment_status(t.u(104031), 'confirmed')$$, 'P0002');
select t.as_user(t.u(6));
select t.raises('s104: driver cannot change shipments', $$select public.set_bag_shipment_status(t.u(104031), 'confirmed')$$, 'P0002');
select t.as_user(t.u(5));
select t.raises('s104: pending cannot jump to delivered', $$select public.set_bag_shipment_status(t.u(104031), 'delivered')$$, 'P0001');
select t.eq('s104: booking staff confirms', public.set_bag_shipment_status(t.u(104031), 'confirmed'), 'confirmed');
select t.eq('s104: confirmed can be delivered', public.set_bag_shipment_status(t.u(104031), 'delivered'), 'delivered');
select t.raises('s104: delivered is final', $$select public.set_bag_shipment_status(t.u(104031), 'cancelled')$$, 'P0001');
select t.as_anon();
select t.raises('s104: anon has no execute', $$select public.set_bag_shipment_status(t.u(104031), 'confirmed')$$, '42501');
select t.as_admin();
