-- 0107: place-aware search + place suggestions (places phase D). No table change.
-- public_search_trips (same signature as 0030): origin/destination still match the stored name case-insensitively, and now ALSO match any route whose
--   origin_place_id / destination_place_id equals the place the typed text resolves to (0106 resolve_place). So "Fayoum" finds routes stored as "الفيوم".
-- public_place_suggest(p_q, p_limit): anonymous. Places (cities, governorates without a same-named city) whose Arabic or English key starts with, contains, or
--   is trigram-close to the query (typo tolerance), then up to 4 cities within 120 km of the best text match, marked match = 'near' with distance_km.
--   Reads the public places list only: no tenant data, no ids. Query is cut to 60 chars. Does not say whether a place has trips.
-- ROLLBACK: drop function public.public_place_suggest(text, integer); re-apply public_search_trips from 0030.
set search_path = public, extensions;
create extension if not exists pg_trgm with schema extensions;

create or replace function public.public_search_trips(
  p_origin text default null, p_destination text default null, p_date date default null,
  p_company_id uuid default null, p_limit integer default 50, p_offset integer default 0)
returns table (
  trip_id uuid, company_id uuid, company_name text, company_slug text,
  route_id uuid, origin_name text, destination_name text,
  departure_at timestamptz, arrival_at timestamptz,
  price numeric, currency char(3), capacity smallint, seats_available integer,
  max_seats_per_booking smallint, timezone text,
  round_trip_price numeric, return_options integer)
language sql stable security definer set search_path = '' as $$
  select t.id, c.id, c.name, c.slug::text,
         r.id, r.origin_name, r.destination_name,
         t.departure_at, t.arrival_at,
         t.price, s.currency, t.capacity, (t.capacity - t.seats_booked)::integer,
         s.max_seats_per_booking, s.timezone,
         case when ro.n > 0 then t.round_trip_price end, coalesce(ro.n, 0)::integer
  from public.trips t
  join public.companies c        on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.website_settings w on w.company_id = t.company_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  cross join lateral (select app_private.resolve_place(p_origin) as o, app_private.resolve_place(p_destination) as d) pl
  left join lateral (
    select count(*) as n from public.trips rt
     where t.round_trip_price is not null and rt.outbound_trip_id = t.id and rt.company_id = t.company_id
       and app_private.is_trip_public(rt.id)
  ) ro on true
  where t.status = 'scheduled'
    and t.departure_at > now() + make_interval(mins => s.booking_cutoff_minutes)
    and s.booking_enabled and w.is_published
    and c.deleted_at is null and c.status in ('trial', 'active')
    and app_private.has_live_subscription(c.id)
    and r.is_active and r.deleted_at is null
    and (p_company_id  is null or t.company_id = p_company_id)
    and (p_origin is null or lower(r.origin_name) = lower(trim(p_origin)) or r.origin_place_id = pl.o)
    and (p_destination is null or lower(r.destination_name) = lower(trim(p_destination)) or r.destination_place_id = pl.d)
    and (p_date        is null or (t.departure_at at time zone s.timezone)::date = p_date)
  order by t.departure_at, t.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset least(greatest(coalesce(p_offset, 0), 0), 1000)
$$;
revoke all on function public.public_search_trips(text, text, date, uuid, integer, integer) from public;
grant execute on function public.public_search_trips(text, text, date, uuid, integer, integer) to anon, authenticated;

create function public.public_place_suggest(p_q text, p_limit integer default 8)
returns table (slug text, kind text, name_ar text, name_en text, governorate_ar text, governorate_en text, match text, distance_km integer)
language sql stable security definer set search_path = '' as $$
  with q as (select app_private.place_key(left(coalesce(p_q, ''), 60)) as k),
  cand as (
    select p.id, p.kind, p.slug, p.name_ar, p.name_en, p.lat, p.lng, p.parent_id,
           app_private.place_key(p.name_ar) as ka, app_private.place_key(p.name_en) as ke
      from public.places p
     where p.is_active and p.kind in ('city', 'governorate')
       and not (p.kind = 'governorate' and exists (select 1 from public.places c where c.parent_id = p.id and c.slug = p.slug and c.is_active))
  ),
  txt as (
    select c.*, case when c.ka like q.k || '%' or c.ke like q.k || '%' then 0
                     when c.ka like '%' || q.k || '%' or c.ke like '%' || q.k || '%' then 1 else 2 end as rank,
           greatest(extensions.similarity(c.ka, q.k), extensions.similarity(c.ke, q.k)) as sim
      from cand c, q
     where q.k <> '' and (c.ka like '%' || q.k || '%' or c.ke like '%' || q.k || '%'
                          or (length(q.k) >= 4 and greatest(extensions.similarity(c.ka, q.k), extensions.similarity(c.ke, q.k)) >= 0.25))
     order by rank, sim desc, (c.kind = 'city') desc, c.name_en
     limit least(greatest(coalesce(p_limit, 8), 1), 12)
  ),
  anchor as (select * from txt order by rank, sim desc, (kind = 'city') desc, name_en limit 1),
  near as (
    select c.*, round(6371 * 2 * asin(sqrt(least(1, power(sin(radians(c.lat - a.lat) / 2), 2)
             + cos(radians(a.lat)) * cos(radians(c.lat)) * power(sin(radians(c.lng - a.lng) / 2), 2)))))::integer as km
      from cand c cross join anchor a
     where c.kind = 'city' and c.id <> a.id and c.lat is not null and a.lat is not null
       and c.id not in (select id from txt)
     order by km, c.name_en
     limit 4
  ),
  allrows as (
    select id, kind, slug, name_ar, name_en, parent_id, 'text'::text as match, null::integer as km, 0 as ord, rank, sim from txt
    union all select id, kind, slug, name_ar, name_en, parent_id, 'near', km, 1, 0, 0 from near where km <= 120
  )
  select r.slug, r.kind, r.name_ar, r.name_en,
         case when r.kind = 'city' then g.name_ar else r.name_ar end, case when r.kind = 'city' then g.name_en else r.name_en end,
         r.match, r.km
    from allrows r left join public.places g on g.id = r.parent_id
   order by r.ord, r.rank, r.sim desc, r.km nulls first, r.name_en
$$;
revoke all on function public.public_place_suggest(text, integer) from public;
grant execute on function public.public_place_suggest(text, integer) to anon, authenticated;
