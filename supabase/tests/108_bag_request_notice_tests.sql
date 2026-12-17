-- 108: staff notice for a new bag request (0118). Requires 01 fixtures + 05 + 08 + 0116. Written, not run.
select t.as_admin();
delete from t.results where name like 's108: %';
insert into auth.users (id, email) values (t.u(108001), 's108@test.dev') on conflict do nothing;
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) values
  (t.u(108101), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1081 days', now() + interval '1081 days 2 hours', 40, 10, 'scheduled', 5, 2, true, 25);

-- the request goes in as admin so the test does not depend on the captcha pass; the trigger is what is under test
insert into customers (id, company_id, full_name, phone) values (t.u(108201), t.u(101), 'Notice sender', '+201000108001') on conflict do nothing;
insert into bag_shipments (id, company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone, pickup_stop_id, dropoff_stop_id, status)
  select t.u(108301), t.u(101), t.u(108101), t.u(108201), 2, 25, 50, 'EGP', 'S', '+201000108001', 'R', '+201000108002',
         (select id from route_stops where route_id = t.u(201) order by stop_order limit 1), (select id from route_stops where route_id = t.u(201) order by stop_order desc limit 1), 'pending';
select t.eq('s108: booking staff (bookings.write) got the notice', (select count(*) from notifications where event_key = 'bag.request_received' and related_entity_id = t.u(108301) and recipient_user_id = t.u(5) and company_id = t.u(101)), 1::bigint);
select t.eq('s108: staff of another company got nothing', (select count(*) from notifications where event_key = 'bag.request_received' and related_entity_id = t.u(108301) and recipient_user_id = t.u(7)), 0::bigint);
select t.eq('s108: the notice links to the bag requests page', (select link from notifications where event_key = 'bag.request_received' and related_entity_id = t.u(108301) and recipient_user_id = t.u(5) limit 1), '/dashboard/bag-shipments');
