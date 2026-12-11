-- 0106: routes get origin_place_id / destination_place_id (places list, 0105). Names stay as the display text.
-- The ids are DERIVED, never accepted from a client: a trigger recomputes them from origin_name / destination_name on every insert and update
-- (match = place_key of the name equals the key of a place's Arabic or English name; exactly one city wins, else exactly one governorate, else null).
-- So the route form can pick from the list or type a free name (a university, a station) and both stay consistent; nothing in the RPCs changes.
-- A name that matches no place (or more than one) leaves the id null; the route still works as before.
-- ROLLBACK: drop trigger "105_route_places" on public.routes; drop function app_private.routes_resolve_places(); drop function app_private.resolve_place(text);
--           alter table public.routes drop column origin_place_id, drop column destination_place_id;
alter table public.routes
  add column origin_place_id uuid references public.places (id) on delete restrict,
  add column destination_place_id uuid references public.places (id) on delete restrict;
create index routes_origin_place_idx on public.routes (origin_place_id) where origin_place_id is not null;
create index routes_destination_place_idx on public.routes (destination_place_id) where destination_place_id is not null;

create function app_private.resolve_place(p_name text) returns uuid language sql stable security definer set search_path = '' as $$
  with k as (select app_private.place_key(p_name) as key),
  hit as (
    select p.id, p.kind from public.places p, k
    where p.is_active and p.kind in ('city', 'governorate') and k.key <> ''
      and (app_private.place_key(p.name_en) = k.key or app_private.place_key(p.name_ar) = k.key)
  )
  select coalesce(
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'city'),
    (select case when count(*) = 1 then min(id::text)::uuid end from hit where kind = 'governorate'));
$$;
revoke all on function app_private.resolve_place(text) from public, anon, authenticated;

create function app_private.routes_resolve_places() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.origin_place_id := app_private.resolve_place(new.origin_name);
  new.destination_place_id := app_private.resolve_place(new.destination_name);
  return new;
end $$;
revoke all on function app_private.routes_resolve_places() from public, anon, authenticated;
create trigger "105_route_places" before insert or update of origin_name, destination_name, origin_place_id, destination_place_id on public.routes
  for each row execute function app_private.routes_resolve_places();

update public.routes set origin_name = origin_name;
