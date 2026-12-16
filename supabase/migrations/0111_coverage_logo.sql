-- 0111: public_marketplace_coverage also returns each company's logo path (public bucket only), so the home page can show it.
-- Same rows, same gate, same order and limit as 0103; one new column. logo_path is the storage path of website_settings.logo_media_id
-- ONLY when that media is the company's own object in the public bucket, not deleted, and a raster image (png/jpeg/webp); otherwise null.
-- A logo is public by design (it is on the company's published site). Nothing else about the media is returned.
-- Rolling deploy: the code reads logo_path as optional, so either order is safe. The drop and create run in this one migration transaction.
-- ROLLBACK: drop function public.public_marketplace_coverage(integer); then re-run 0103's create function and grants.
set search_path = public, extensions;

drop function public.public_marketplace_coverage(integer);

create function public.public_marketplace_coverage(p_limit integer default 50)
returns table (company_name text, company_slug text, origin_name text, destination_name text, lowest_price numeric, currency char(3), logo_path text)
language sql stable security definer set search_path = '' as $$
  select c.name, c.slug::text, r.origin_name, r.destination_name, min(t.price), s.currency, m.storage_path
  from public.trips t
  join public.companies c        on c.id = t.company_id
  join public.company_settings s on s.company_id = t.company_id
  join public.website_settings w on w.company_id = t.company_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  left join public.media m       on m.company_id = c.id and m.id = w.logo_media_id and m.bucket = 'company-public'
                                and m.deleted_at is null and m.mime_type in ('image/png', 'image/jpeg', 'image/webp')
  where t.status = 'scheduled'
    and t.departure_at > now() + make_interval(mins => s.booking_cutoff_minutes)
    and s.booking_enabled and w.is_published
    and c.deleted_at is null and c.status in ('trial', 'active')
    and app_private.has_live_subscription(c.id)
    and r.is_active and r.deleted_at is null
  group by c.id, c.name, c.slug, r.id, r.origin_name, r.destination_name, s.currency, m.storage_path
  order by c.name, r.origin_name, r.destination_name, r.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
$$;
revoke all on function public.public_marketplace_coverage(integer) from public;
grant execute on function public.public_marketplace_coverage(integer) to anon, authenticated;
