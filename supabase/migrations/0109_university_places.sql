-- 0109: universities as places (SEO phase: university hub pages).
-- A university is a places row of kind 'university' whose parent is the CITY it is in (coordinates are borrowed from that city: nearness only).
-- `aliases` are extra names that resolve to the same place (gate names, spellings used in route names); matched with place_key like the names.
-- resolve_place now prefers exactly one university, then one city, then one governorate, so a route that ends at "Galala University" gets
--   destination_place_id and shares the place-keyed route page (fayoum-to-galala-university). Suggestions list universities too.
-- public_route_pages also returns the destination place slug and kind (null unless BOTH ends are known places), which the hub pages filter on.
-- Seed: Galala University only (the one real routes use today). More universities are added by later migrations.
-- ROLLBACK: update public.routes set destination_place_id = null where destination_place_id in (select id from public.places where kind = 'university');
--           delete from public.places where kind = 'university'; re-apply resolve_place (0106), public_place_suggest (0107), public_route_pages (0108); alter table public.places drop column aliases;
--           alter table public.places drop constraint places_kind_check, add constraint places_kind_check check (kind in ('country', 'governorate', 'city'));
set search_path = public, extensions;

alter table public.places drop constraint places_kind_check;
alter table public.places add constraint places_kind_check check (kind in ('country', 'governorate', 'city', 'university'));
alter table public.places add column aliases text[] not null default '{}';

insert into public.places (kind, parent_id, country, slug, name_ar, name_en, lat, lng, sort_order, aliases)
select 'university', c.id, 'EG', 'galala-university', 'جامعة الجلالة', 'Galala University', c.lat, c.lng, 1,
       array['بوابة جامعة الجلالة رقم ١', 'جامعة الجلالة بوابة ١']
  from public.places c where c.kind = 'city' and c.country = 'EG' and c.slug = 'new-galala';

create or replace function app_private.resolve_place(p_name text) returns uuid language sql stable security definer set search_path = '' as $$
  with k as (select app_private.place_key(p_name) as key),
  hit as (
    select p.id, p.kind from public.places p, k
    where p.is_active and p.kind in ('university', 'city', 'governorate') and k.key <> ''
      and (app_private.place_key(p.name_en) = k.key or app_private.place_key(p.name_ar) = k.key
           or exists (select 1 from unnest(p.aliases) a where app_private.place_key(a) = k.key))
  )
  select coalesce(
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'university'),
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'city'),
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'governorate'));
$$;

-- Re-derive the ids of existing routes (the trigger recomputes them from the names).
update public.routes set origin_name = origin_name;

create or replace function public.public_place_suggest(p_q text, p_limit integer default 8)
returns table (slug text, kind text, name_ar text, name_en text, governorate_ar text, governorate_en text, match text, distance_km integer)
language sql stable security definer set search_path = '' as $$
  with q as (select app_private.place_key(left(coalesce(p_q, ''), 60)) as k),
  cand as (
    select p.id, p.kind, p.slug, p.name_ar, p.name_en, p.lat, p.lng, p.parent_id,
           app_private.place_key(p.name_ar) as ka, app_private.place_key(p.name_en) as ke
      from public.places p
     where p.is_active and p.kind in ('university', 'city', 'governorate')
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
         case when r.kind in ('city', 'university') then g.name_ar else r.name_ar end, case when r.kind in ('city', 'university') then g.name_en else r.name_en end,
         r.match, r.km
    from allrows r left join public.places g on g.id = r.parent_id
   order by r.ord, r.rank, r.sim desc, r.km nulls first, r.name_en
$$;

drop function public.public_route_pages(integer);
create function public.public_route_pages(p_limit integer default 200)
returns table (slug text, origin_name text, destination_name text, origin_ar text, origin_en text, destination_ar text, destination_en text, company_count integer, next_departure timestamptz, destination_slug text, destination_kind text)
language sql stable security definer set search_path = '' as $$
  select coalesce(po.slug || '-to-' || pd.slug, app_private.place_key(r.origin_name) || '-to-' || app_private.place_key(r.destination_name)) as slug,
         min(r.origin_name), min(r.destination_name), min(case when pd.id is not null then po.name_ar end), min(case when pd.id is not null then po.name_en end), min(case when po.id is not null then pd.name_ar end), min(case when po.id is not null then pd.name_en end), count(distinct c.id)::integer, min(t.departure_at),
         min(case when po.id is not null then pd.slug end), min(case when po.id is not null then pd.kind end)
  from public.trips t
  join public.companies c        on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.website_settings w on w.company_id = t.company_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  left join public.places po     on po.id = r.origin_place_id
  left join public.places pd     on pd.id = r.destination_place_id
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
