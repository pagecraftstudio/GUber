-- 109: staff create_booking with bags (0119). Requires 01 fixtures + 05 + 08 + 0113. Written, not run.
select t.as_admin();
delete from t.results where name like 's109: %';
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status, bag_capacity, max_bags_per_passenger) values
  (t.u(109101), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1091 days', now() + interval '1091 days 2 hours', 40, 10, 'scheduled', 3, 2),
  (t.u(109102), t.u(101), t.u(201), t.u(221), t.u(231), now() + interval '1092 days', now() + interval '1092 days 2 hours', 40, 10, 'scheduled', 0, 0);

select t.as_user(t.u(5));
select t.eq('s109: staff booking stores bags', (select (public.create_booking(t.u(109101), 'Bag Rider', '+201000109001', 1, p_bags => 2, p_idempotency_key => 's109-a'))->>'seats_count'), '1');
select t.eq('s109: bags_count saved', (select bags_count from bookings where idempotency_key = 's109-a'), 2::smallint);
select t.eq('s109: replay with different bags = conflict', left(t.err_of($$select public.create_booking(t.u(109101), 'Bag Rider', '+201000109001', 1, p_bags => 1, p_idempotency_key => 's109-a')$$), 5), '23505');
select t.eq('s109: above the per-passenger max is refused', t.err_of($$select public.create_booking(t.u(109101), 'Over', '+201000109002', 1, p_bags => 3)$$), 'P0001|too many bags for this trip');
select t.eq('s109: capacity (3) left 1; 2 more is refused', t.err_of($$select public.create_booking(t.u(109101), 'Full', '+201000109003', 1, p_bags => 2)$$), 'P0001|no bag space left on this trip');
select t.eq('s109: trip with no bag capacity blocks any bag (staff too)', t.err_of($$select public.create_booking(t.u(109102), 'Zero', '+201000109004', 1, p_bags => 1)$$), 'P0001|too many bags for this trip');
select t.eq('s109: negative bags invalid', t.err_of($$select public.create_booking(t.u(109101), 'Neg', '+201000109005', 1, p_bags => -1)$$), '22023|invalid bags');
select t.eq('s109: no bags still works on a no-bag trip', (select (public.create_booking(t.u(109102), 'None', '+201000109006', 1))->>'seats_count'), '1');
select t.as_user(t.u(7));
select t.eq('s109: other company cannot book bags on this trip', t.err_of($$select public.create_booking(t.u(109101), 'X', '+201000109007', 1, p_bags => 1)$$), 'P0002|trip not found');
select t.as_admin();
