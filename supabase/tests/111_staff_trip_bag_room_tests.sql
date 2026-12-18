-- 111: staff_trip_bag_room (0122). Requires 01 fixtures + 0113 + 0122.
select t.as_admin();
delete from t.results where name like 's111: %';
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger) values
  (t.u(111101), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1111 days', now() + interval '1111 days 2 hours', 40, 10, 'scheduled', 5, 2);

select t.as_user(t.u(5));
select public.create_booking(t.u(111101), 'Room Rider', '+201000111001', 1, p_bags => 2);
select t.eq('s111: booking staff sees max and bags left', (select (max_bags_per_passenger::text || '/' || bags_left::text) from public.staff_trip_bag_room(array[t.u(111101)])), '2/3');
select t.as_user(t.u(7));
select t.eq('s111: other company gets nothing', (select count(*) from public.staff_trip_bag_room(array[t.u(111101)])), 0::bigint);
select t.as_admin();
