-- 0108: route pages keyed by place (SEO phase E). Replaces public_route_page / public_route_pages (0104), which return more columns.
-- Canonical slug = origin place slug || '-to-' || destination place slug (English, e.g. fayoum-to-cairo) when BOTH route ends resolved to a place (0106);
--   otherwise the 0104 name-key slug. So "Fayoum"/"الفيوم" routes of different companies share ONE page, and the page has both Arabic and English city names.
-- public_route_page still accepts the old 0104 name-key slug (so existing links keep working); it returns route_slug, the canonical one, and the app redirects to it.
-- New output: route_slug, origin_ar/en, destination_ar/en (null when the end is not a known place). Same eligibility gate and same privacy as 0104.
-- ROLLBACK: re-apply the two functions from 0104 (drop these first).
set search_path = public, extensions;

drop function public.public_route_page(text, integer);
drop function public.public_route_pages(integer);

create function public.public_route_page(p_slug text, p_limit integer default 30)
returns table (route_slug text, company_name text, company_slug text, origin_name text, destination_name text, origin_ar text, origin_en text, destination_ar text, destination_en text, departure_at timestamptz, timezone text, price numeric, currency char(3))
language sql stable security definer set search_path = '' as $$
  select coalesce(po.slug || '-to-' || pd.slug, app_private.place_key(r.origin_name) || '-to-' || app_private.place_key(r.destination_name)),
         c.name, c.slug::text, r.origin_name, r.destination_name, case when pd.id is not null then po.name_ar end, case when pd.id is not null then po.name_en end, case when po.id is not null then pd.name_ar end, case when po.id is not null then pd.name_en end, t.departure_at, s.timezone, t.price, s.currency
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
    and lower(trim(coalesce(p_slug, ''))) in (po.slug || '-to-' || pd.slug, app_private.place_key(r.origin_name) || '-to-' || app_private.place_key(r.destination_name))
  order by t.departure_at, t.id
  limit least(greatest(coalesce(p_limit, 30), 1), 100)
$$;
revoke all on function public.public_route_page(text, integer) from public;
grant execute on function public.public_route_page(text, integer) to anon, authenticated;

create function public.public_route_pages(p_limit integer default 200)
returns table (slug text, origin_name text, destination_name text, origin_ar text, origin_en text, destination_ar text, destination_en text, company_count integer, next_departure timestamptz)
language sql stable security definer set search_path = '' as $$
  select coalesce(po.slug || '-to-' || pd.slug, app_private.place_key(r.origin_name) || '-to-' || app_private.place_key(r.destination_name)) as slug,
         min(r.origin_name), min(r.destination_name), min(case when pd.id is not null then po.name_ar end), min(case when pd.id is not null then po.name_en end), min(case when po.id is not null then pd.name_ar end), min(case when po.id is not null then pd.name_en end), count(distinct c.id)::integer, min(t.departure_at)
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
