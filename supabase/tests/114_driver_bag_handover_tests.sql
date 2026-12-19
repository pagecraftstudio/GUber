-- 114: driver bag handover (0125). Requires 01 fixtures + 0113..0118 + 0125.
select t.as_admin();
delete from t.results where name like 's114: %';
insert into auth.users (id, email) values (t.u(114001), 's114a@test.dev'), (t.u(114002), 's114b@test.dev'), (t.u(114003), 's114c@test.dev'), (t.u(114004), 's114cust@test.dev') on conflict do nothing;
update subscriptions set plan_id = (select id from plans where code = 'professional') where company_id in (t.u(101), t.u(102));
insert into company_users (company_id, user_id, role_id)
  select v.c, t.u(v.u), r.id from (values (t.u(101), 114001), (t.u(101), 114002), (t.u(102), 114003)) v(c, u) join roles r on r.key = 'driver';
insert into drivers (id, company_id, user_id, full_name, phone) values
  (t.u(114021), t.u(101), t.u(114001), 'S114 driver one', '+201000114001'),
  (t.u(114022), t.u(101), t.u(114002), 'S114 driver two', '+201000114002'),
  (t.u(114023), t.u(102), t.u(114003), 'S114 driver B', '+201000114003');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(114001), t.u(101), 'S114 route', 'Fayoum', 'Cairo');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(114011), t.u(101), t.u(114001), 'S114 a', 1, 'pickup'), (t.u(114012), t.u(101), t.u(114001), 'S114 b', 2, 'dropoff');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) values
  (t.u(114101), t.u(101), t.u(114001), t.u(221), t.u(114021), now() + interval '1141 days', now() + interval '1141 days 2 hours', 40, 10, 'scheduled', 9, 2, true, 25);
insert into customers (id, company_id, user_id, full_name, phone) values (t.u(114201), t.u(101), t.u(114004), 'S114 sender', '+201000114010') on conflict do nothing;
insert into bag_shipments (id, company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone, pickup_stop_id, dropoff_stop_id, status)
  select v.id, t.u(101), t.u(114101), t.u(114201), 2, 25, 50, 'EGP', 'Sender ' || v.n, '+201000114011', 'Receiver ' || v.n, '+201000114012',
         t.u(114011), t.u(114012), v.st
    from (values (t.u(114301), 'one', 'confirmed'), (t.u(114302), 'pending', 'pending'), (t.u(114303), 'rejected', 'rejected')) v(id, n, st);

select t.as_user(t.u(114001));
select t.eq('s114: driver sees only the confirmed request', (select count(*) from public.driver_trip_bags(t.u(114101))), 1::bigint);
select t.eq('s114: names, stops and phones are returned', (select (sender_name || '/' || receiver_phone || '/' || (pickup_stop is not null)::text) from public.driver_trip_bags(t.u(114101))), 'Sender one/+201000114012/true'::text);
select t.raises('s114: cannot deliver before pickup', $$select public.driver_mark_bags(t.u(114101), t.u(114301), 'delivered')$$, '23514');
select t.raises('s114: pending request is not found', $$select public.driver_mark_bags(t.u(114101), t.u(114302), 'picked_up')$$, 'P0002');
select t.raises('s114: bad action', $$select public.driver_mark_bags(t.u(114101), t.u(114301), 'lost')$$, '22023');
select t.eq('s114: picked up changes once', (public.driver_mark_bags(t.u(114101), t.u(114301), 'picked_up') ->> 'changed'), 'true');
select t.eq('s114: repeat tap is a no-op', (public.driver_mark_bags(t.u(114101), t.u(114301), 'picked_up') ->> 'changed'), 'false');
select t.as_admin();
select t.eq('s114: pickup stamped with the driver', (select picked_up_by::text from bag_shipments where id = t.u(114301)), t.u(114021)::text);
select t.eq('s114: customer notified of pickup', (select count(*) from notifications where event_key = 'bag.picked_up' and recipient_user_id = t.u(114004) and related_entity_id = t.u(114301)), 1::bigint);
select t.eq('s114: booking staff notified', (select count(*) from notifications where event_key = 'bag.driver_update' and recipient_user_id = t.u(5) and related_entity_id = t.u(114301)), 1::bigint);
select t.eq('s114: audit written', (select count(*) from audit_logs where action = 'bag_shipment.picked_up' and entity_id = t.u(114301)), 1::bigint);
select t.as_user(t.u(114001));
select t.eq('s114: delivered', (public.driver_mark_bags(t.u(114101), t.u(114301), 'delivered') ->> 'changed'), 'true');
select t.eq('s114: status delivered and phones hidden', (select status || ':' || coalesce(sender_phone, 'null') || ':' || coalesce(receiver_phone, 'null') from public.driver_trip_bags(t.u(114101))), 'delivered:null:null');
select t.as_admin();
select t.eq('s114: customer notified of delivery', (select count(*) from notifications where event_key = 'bag.delivered' and recipient_user_id = t.u(114004)), 1::bigint);

select t.as_user(t.u(114002));
select t.raises('s114: another driver of the company is refused (list)', $$select * from public.driver_trip_bags(t.u(114101))$$, 'P0002');
select t.raises('s114: another driver of the company is refused (mark)', $$select public.driver_mark_bags(t.u(114101), t.u(114301), 'picked_up')$$, 'P0002');
select t.as_user(t.u(114003));
select t.raises('s114: other company driver refused', $$select * from public.driver_trip_bags(t.u(114101))$$, 'P0002');
select t.as_user(t.u(5));
select t.raises('s114: booking staff is not a driver', $$select * from public.driver_trip_bags(t.u(114101))$$, 'P0002');
select t.as_admin();
