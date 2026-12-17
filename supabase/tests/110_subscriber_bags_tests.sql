-- 110: bags on subscriber bookings (0120). Needs 01 fixtures and 30 (route 'Sub-Go' with its plan 'Monthly'); same fixture style as 51. Company A = 101.
select t.as_admin();
delete from t.results where name like 's110: %';
create or replace function t.cnt110(p text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute p into n; return n; end $$;
insert into auth.users (id, email) values (t.u(110001), 's110@test.dev') on conflict do nothing;
update public.profiles set phone = '+201000110001', full_name = 'Member S110' where id = t.u(110001);
insert into public.route_subscriptions (company_id, plan_id, user_id, masar_id, member_name, member_phone, status, price, currency, valid_from, valid_to, paid_at)
select t.u(101), (select id from public.route_plans where name = 'Monthly' and route_id = t.sub_route('Sub-Go') limit 1), t.u(110001),
       (select masar_id from public.profiles where id = t.u(110001)), 'Member S110', '+201000110001', 'active', 900, 'EGP', current_date, current_date + 1200, now();
-- three go trips on three different days: bag room 3 (max 2 per passenger), no bag room, bag room 3 again (for the "invalid" case)
insert into public.trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger)
select x.id, t.u(101), t.sub_route('Sub-Go'), t.u(221), t.u(231), date_trunc('day', now()) + x.d + interval '7 hours', date_trunc('day', now()) + x.d + interval '9 hours', 40, 5, 'scheduled', x.bc, x.mb
from (values (t.u(110101), interval '1101 days', 3, 2), (t.u(110102), interval '1102 days', 0, 0), (t.u(110103), interval '1103 days', 3, 2)) as x(id, d, bc, mb);
select t.eq('s110: fixture: the three trips are public', t.cnt110($$select count(*) from public.trips where id in (t.u(110101), t.u(110102), t.u(110103)) and app_private.is_trip_public(id)$$), 3::bigint);

select t.as_user(t.u(110001));
select t.eq('s110: more bags than the per-passenger max (2) is refused', t.err50($$select public.create_my_subscriber_trip_booking(t.u(110101), null, null, 3)$$), 'P0001');
select t.eq('s110: no bag room on the trip blocks any bag', t.err50($$select public.create_my_subscriber_trip_booking(t.u(110102), null, null, 1)$$), 'P0001');
select t.eq('s110: invalid bag counts are refused before anything is booked', t.err50($$select public.create_my_subscriber_trip_booking(t.u(110103), null, null, -1)$$) || '/' || t.err50($$select public.create_my_subscriber_trip_booking(t.u(110103), null, null, 51)$$), '22023/22023');
select t.eq('s110: ...nothing was created by the refused calls', t.cnt110($$select count(*) from public.bookings where trip_id in (t.u(110101), t.u(110102), t.u(110103))$$), 0::bigint);
select t.passes('s110: two bags within the limit', $$select public.create_my_subscriber_trip_booking(t.u(110101), null, null, 2)$$);
select t.as_admin();
select t.eq('s110: bags saved on the free subscriber booking', (select bags_count || '/' || seats_count || '/' || total_amount from public.bookings where trip_id = t.u(110101) and created_by = t.u(110001)), '2/1/0.00');
select t.as_user(t.u(110001));
select t.passes('s110: a booking without bags still works (old callers)', $$select public.create_my_subscriber_trip_booking(t.u(110103))$$);
select t.as_admin();
select t.eq('s110: ...with 0 bags', (select bags_count from public.bookings where trip_id = t.u(110103) and created_by = t.u(110001)), 0::smallint);
select t.as_admin();
