-- 107: bags on the booking lists (0117). Requires 01 fixtures + 05 + 08. Written, not run.
select t.as_admin();
delete from t.results where name like 's107: %';
insert into auth.users (id, email) values (t.u(107001), 's107@test.dev') on conflict do nothing;
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger) values
  (t.u(107101), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1071 days', now() + interval '1071 days 2 hours', 40, 10, 'scheduled', 5, 3);

select t.as_user(t.u(107001));
select public.create_my_booking(t.u(107101), 1, 'List rider', '+201000107001', p_idempotency_key => 's107-a', p_bags => 2);
select t.eq('s107: customer list shows own bags', (select bags_count from public.my_booking_details() where trip_id = t.u(107101)), 2::smallint);

select t.as_user(t.u(5));
select t.eq('s107: staff list shows bags', (select bags_count from public.booking_list where trip_id = t.u(107101)), 2::smallint);
select t.as_user(t.u(7));
select t.eq('s107: other company sees nothing', (select count(*) from public.booking_list where trip_id = t.u(107101)), 0::bigint);
select t.as_admin();
