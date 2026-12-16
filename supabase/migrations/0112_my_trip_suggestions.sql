-- 0112: public.my_trip_suggestions(): up to 4 bookable trips picked for the SIGNED-IN user from their own bookings and active subscriptions.
-- Signals (reason): 'subscription' = an upcoming trip on a route with the user's active subscription; 'route' = a route they booked in the last
-- 12 months (confirmed or completed), closest to the time of day of their latest booking; 'return' = the reverse route of one of those, same company.
-- Identity comes ONLY from auth.uid() (my_customer_ids, route_subscriptions.user_id); no argument can name another user.
-- Returns the public_search_trips columns plus reason, with the same gate as public search (is_trip_public, live company subscription, active
-- route, seats left, not already booked by the user), trips in the next 14 days, at most 2 per route. Nothing about the history is returned beyond the reason word.
-- ROLLBACK: drop function public.my_trip_suggestions();
set search_path = public, extensions;

create function public.my_trip_suggestions()
returns table (
  trip_id uuid, company_id uuid, company_name text, company_slug text, route_id uuid, origin_name text, destination_name text,
  departure_at timestamptz, arrival_at timestamptz, price numeric, currency char(3), capacity smallint, seats_available integer,
  max_seats_per_booking smallint, timezone text, round_trip_price numeric, return_options integer, reason text)
language sql stable security definer set search_path = '' as $$
  with hist as (
    select bt.company_id, bt.route_id, br.origin_name, br.destination_name,
           ((array_agg(bt.departure_at order by bt.departure_at desc))[1] at time zone s.timezone)::time as usual_time
    from public.bookings b
    join public.trips bt on bt.company_id = b.company_id and bt.id = b.trip_id
    join public.routes br on br.company_id = bt.company_id and br.id = bt.route_id
    join public.company_settings s on s.company_id = bt.company_id
    where b.customer_id in (select app_private.my_customer_ids())
      and b.status in ('confirmed', 'completed') and bt.departure_at > now() - interval '12 months'
    group by bt.company_id, bt.route_id, br.origin_name, br.destination_name, s.timezone
  ),
  subs as (
    select distinct pl.company_id, pl.route_id
    from public.route_subscriptions rs
    join public.route_plans pl on pl.company_id = rs.company_id and pl.id = rs.plan_id
    where rs.user_id = auth.uid() and rs.status = 'active' and rs.valid_to >= app_private.company_day(rs.company_id, now())
  ),
  want as (
    select company_id, route_id, 'subscription'::text as reason, 1 as pri, null::time as usual_time from subs
    union all select company_id, route_id, 'route', 2, usual_time from hist
    union all select r2.company_id, r2.id, 'return', 3, h.usual_time
      from hist h join public.routes r2 on r2.company_id = h.company_id and r2.id <> h.route_id
       and lower(r2.origin_name) = lower(h.destination_name) and lower(r2.destination_name) = lower(h.origin_name)
  ),
  cand as (
    select t.id as tid, w.reason, w.pri,
           coalesce(abs(extract(epoch from ((t.departure_at at time zone s.timezone)::time - w.usual_time))), 0) as gap,
           t.departure_at,
           row_number() over (partition by t.id order by w.pri) as dup,
           t.route_id as rid
    from want w
    join public.trips t on t.company_id = w.company_id and t.route_id = w.route_id
    join public.company_settings s on s.company_id = t.company_id
    join public.routes r on r.company_id = t.company_id and r.id = t.route_id
    where t.departure_at < now() + interval '14 days' and t.capacity > t.seats_booked
      and r.is_active and r.deleted_at is null
      and not exists (select 1 from public.bookings ob where ob.trip_id = t.id and ob.status in ('pending', 'confirmed')
                        and ob.customer_id in (select app_private.my_customer_ids()))
      and app_private.is_trip_public(t.id) and app_private.has_live_subscription(t.company_id)
  ),
  ranked as (
    select c.*, row_number() over (partition by c.rid order by c.pri, c.gap, c.departure_at) as per_route
    from cand c where c.dup = 1
  )
  select t.id, c.id, c.name, c.slug::text, r.id, r.origin_name, r.destination_name, t.departure_at, t.arrival_at, t.price, s.currency, t.capacity,
         (t.capacity - t.seats_booked)::integer, s.max_seats_per_booking, s.timezone,
         case when ro.n > 0 then t.round_trip_price end, coalesce(ro.n, 0)::integer, k.reason
  from ranked k
  join public.trips t on t.id = k.tid
  join public.companies c on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.routes r on r.company_id = t.company_id and r.id = t.route_id
  left join lateral (
    select count(*) as n from public.trips rt
     where t.round_trip_price is not null and rt.outbound_trip_id = t.id and rt.company_id = t.company_id and app_private.is_trip_public(rt.id)
  ) ro on true
  where k.per_route <= 2
  order by k.pri, k.gap, t.departure_at, t.id
  limit 4
$$;
revoke all on function public.my_trip_suggestions() from public, anon;
grant execute on function public.my_trip_suggestions() to authenticated;
