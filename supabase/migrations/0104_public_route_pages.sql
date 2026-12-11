-- 0104: public route pages (SEO S5). Two anonymous read functions and one helper. No table, no change to any existing object.
--
-- place_key(text): the URL key of a city name. NFKC, lower case, Arabic marks and tatweel removed, alef/ya/ta-marbuta variants unified,
--   everything that is not a-z, 0-9 or an Arabic letter/digit becomes "-", ends trimmed. Companies type city names as free text, so the key
--   is what makes "Fayoum", " fayoum " and "الفَيُّوم"/"الفيوم" land on one page. It is computed here ONLY: the app takes slugs from the
--   functions below and never recomputes them.
-- public_route_page(p_slug): upcoming bookable trips (next 14 days, max 30) of every eligible company on the route whose
--   key(origin) || '-to-' || key(destination) equals p_slug. Eligible = exactly the gate of public_search_trips (0021).
--   Shows company name and public slug, the stored city names, local timezone, departure time, price, currency.
--   NEVER shows ids, seats, buses, drivers, customers, bookings.
-- public_route_pages(p_limit): one row per route slug that has at least one such trip: slug, display names, number of companies,
--   next departure. Feeds the sitemap and the home links. A route with no bookable trip simply has no row (and no page).
-- Cost: place_key runs over the eligible trips of the 14-day window. Fine for hundreds of companies; if it shows up in slow queries,
--   add a stored key column on routes.
--
-- ROLLBACK: drop function public.public_route_pages(integer); drop function public.public_route_page(text, integer); drop function app_private.place_key(text);
-- RUNNER NOTE: apply before deploying the code that calls them (the code treats a missing sitemap list as empty; a route page is 404 without them).
set search_path = public, extensions;

create function app_private.place_key(p_name text) returns text language sql stable set search_path = '' as $$
  select trim(both '-' from regexp_replace(
    translate(
      regexp_replace(lower(normalize(coalesce(p_name, ''), NFKC)), '[ً-ْٰـ]', '', 'g'),
      'أإآٱىة', 'اااايه'),
    '[^a-z0-9ء-ي٠-٩]+', '-', 'g'))
$$;
revoke all on function app_private.place_key(text) from public, anon, authenticated;

create function public.public_route_page(p_slug text, p_limit integer default 30)
returns table (company_name text, company_slug text, origin_name text, destination_name text, departure_at timestamptz, timezone text, price numeric, currency char(3))
language sql stable security definer set search_path = '' as $$
  select c.name, c.slug::text, r.origin_name, r.destination_name, t.departure_at, s.timezone, t.price, s.currency
  from public.trips t
  join public.companies c        on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.website_settings w on w.company_id = t.company_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  where t.status = 'scheduled'
    and t.departure_at > now() + make_interval(mins => s.booking_cutoff_minutes)
    and t.departure_at < now() + interval '14 days'
    and s.booking_enabled and w.is_published
    and c.deleted_at is null and c.status in ('trial', 'active')
    and app_private.has_live_subscription(c.id)
    and r.is_active and r.deleted_at is null
    and app_private.place_key(r.origin_name) <> '' and app_private.place_key(r.destination_name) <> ''
    and app_private.place_key(r.origin_name) || '-to-' || app_private.place_key(r.destination_name) = lower(trim(coalesce(p_slug, '')))
  order by t.departure_at, t.id
  limit least(greatest(coalesce(p_limit, 30), 1), 100)
$$;
revoke all on function public.public_route_page(text, integer) from public;
grant execute on function public.public_route_page(text, integer) to anon, authenticated;

create function public.public_route_pages(p_limit integer default 200)
returns table (slug text, origin_name text, destination_name text, company_count integer, next_departure timestamptz)
language sql stable security definer set search_path = '' as $$
  select app_private.place_key(r.origin_name) || '-to-' || app_private.place_key(r.destination_name) as slug,
         min(r.origin_name), min(r.destination_name), count(distinct c.id)::integer, min(t.departure_at)
  from public.trips t
  join public.companies c        on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.website_settings w on w.company_id = t.company_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  where t.status = 'scheduled'
    and t.departure_at > now() + make_interval(mins => s.booking_cutoff_minutes)
    and t.departure_at < now() + interval '14 days'
    and s.booking_enabled and w.is_published
    and c.deleted_at is null and c.status in ('trial', 'active')
    and app_private.has_live_subscription(c.id)
    and r.is_active and r.deleted_at is null
    and app_private.place_key(r.origin_name) <> '' and app_private.place_key(r.destination_name) <> ''
  group by 1
  order by min(t.departure_at), 1
  limit least(greatest(coalesce(p_limit, 200), 1), 500)
$$;
revoke all on function public.public_route_pages(integer) from public;
grant execute on function public.public_route_pages(integer) to anon, authenticated;
