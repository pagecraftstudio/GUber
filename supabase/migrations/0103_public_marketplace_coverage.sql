-- 0103: "Companies and routes available now" for the public home (SEO S2b). One anonymous RPC, no table, no change to any existing object.
--
-- WHAT IT SHOWS (per company + route that has at least one bookable trip right now): company name and public slug, origin and destination city
--   names, lowest upcoming price, currency. Nothing else.
-- WHAT IT NEVER SHOWS: ids, trips, times, seat counts, buses, drivers, customers, bookings, draft/cancelled/departed trips.
-- ELIGIBLE = exactly the gate of public_search_trips (0021): trip scheduled and outside the booking cutoff, booking enabled, website published,
--   company not deleted and trial/active, live subscription, route active and not deleted. Anything else is simply absent.
-- Order: company name, origin, destination. Limit 50 by default, 100 max.
--
-- ROLLBACK: drop function public.public_marketplace_coverage(integer);
-- RUNNER NOTE: apply before deploying the code that calls it (the code treats any failure as "show nothing").
set search_path = public, extensions;

create function public.public_marketplace_coverage(p_limit integer default 50)
returns table (company_name text, company_slug text, origin_name text, destination_name text, lowest_price numeric, currency char(3))
language sql stable security definer set search_path = '' as $$
  select c.name, c.slug::text, r.origin_name, r.destination_name, min(t.price), s.currency
  from public.trips t
  join public.companies c        on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.website_settings w on w.company_id = t.company_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  where t.status = 'scheduled'
    and t.departure_at > now() + make_interval(mins => s.booking_cutoff_minutes)
    and s.booking_enabled and w.is_published
    and c.deleted_at is null and c.status in ('trial', 'active')
    and app_private.has_live_subscription(c.id)
    and r.is_active and r.deleted_at is null
  group by c.id, c.name, c.slug, r.id, r.origin_name, r.destination_name, s.currency
  order by c.name, r.origin_name, r.destination_name, r.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
$$;
revoke all on function public.public_marketplace_coverage(integer) from public;
grant execute on function public.public_marketplace_coverage(integer) to anon, authenticated;
