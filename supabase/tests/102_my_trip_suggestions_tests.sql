-- 102: my_trip_suggestions (0112). Requires 01 fixtures + 05 (company A u(101) published with a bookable setup).
select t.as_admin();
delete from t.results where name like 's102: %';
insert into auth.users (id, email, phone, phone_confirmed_at) values
  (t.u(102001), 's102a@test.dev', '201001110201', now()), (t.u(102002), 's102b@test.dev', '201001110202', now()) on conflict do nothing;
insert into customers (id, company_id, full_name, phone) values
  (t.u(102011), t.u(101), 'S102 rider', '+201001110201'), (t.u(102012), t.u(101), 'S102 other', '+201001110202');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(102021), t.u(101), 'S102 route', 'S102 Fayoum', 'S102 Cairo');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
  select x.id, t.u(101), t.u(102021), t.u(221), t.u(231), now() + x.d, now() + x.d + interval '2 hours', 40, 5, x.st
  from (values (t.u(102031), interval '1 day', 'scheduled'), (t.u(102032), interval '2 days', 'scheduled'),
               (t.u(102033), interval '3 days', 'scheduled'), (t.u(102034), interval '4 days', 'draft')) as x(id, d, st);
insert into bookings (id, company_id, reference, trip_id, customer_id, seats_count, unit_price, total_amount, currency, status, source)
  values (t.u(102041), t.u(101), 'S102-1', t.u(102031), t.u(102011), 1, 40, 40, 'EGP', 'confirmed', 'staff');
select t.as_user(t.u(102001)); select public.claim_my_customer(t.u(101));
create function t.s102(p_user uuid) returns text language plpgsql as $$
declare r text;
begin perform t.as_user(p_user);
  select coalesce(string_agg(trip_id::text || ':' || reason, ',' order by departure_at), 'none') into r from public.my_trip_suggestions();
  perform t.as_admin(); return r; end $$;
select t.eq('s102: same-route trips, not the booked one, not the draft', t.s102(t.u(102001)), t.u(102032)::text || ':route,' || t.u(102033)::text || ':route');
select t.eq('s102: another user with no history gets nothing', t.s102(t.u(102002)), 'none');
select t.as_anon();
select t.eq('s102: anon has no execute', (select t.err_of($$select * from public.my_trip_suggestions()$$) like '42501|%'), true);
select t.as_admin();
update bookings set status = 'cancelled' where id = t.u(102041);
select t.eq('s102: a cancelled booking is not history', t.s102(t.u(102001)), 'none');
