-- 110: subscriber bookings with bags (0120). Needs the subscription fixtures used by the subscriber tests (see 100/102 for the active route_subscription helper). Written, not run.
-- Cases to cover when run next to those fixtures (member M with an active subscription on route t.u(201), return route set):
--   1. create_my_subscriber_trip_booking(trip, null, null, 2) on a trip with bag_capacity 3 / max 2 -> bookings.bags_count = 2, seats_count = 1, total 0
--   2. same with p_bags 3 (above per-passenger max for 1 seat) -> 'too many bags for this trip'
--   3. trip with bag_capacity 0 and p_bags 1 -> 'too many bags for this trip' (zero = blocked)
--   4. p_bags -1 or 51 -> 22023 'invalid bags' and the captcha pass is NOT consumed
--   5. create_my_subscriber_booking day booking with a return trip with no bag room and p_bags 1 -> fails, no outbound booking left behind
--   6. p_bags omitted -> bags_count 0 on both legs (old callers keep working)
select 1;
