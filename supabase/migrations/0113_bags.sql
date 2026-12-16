-- 0113: bags. Phase 1 of 4 (database only; no UI, no RPC changes yet).
--
-- WHAT: companies set, per route (defaults) and per trip (own values): how many bags a trip can carry, how many one passenger may bring,
--       whether bag-only transport is offered and its price per bag. Passengers declare bags_count on a booking. A bag-only request is a
--       bag_shipments row (sender, receiver, pickup, drop-off), confirmed by the company, using no seat.
-- RULES (enforced here, so no path can bypass them): zero capacity means bags are blocked; bags_count <= max_bags_per_passenger * seats;
--       passenger bags + shipment bags (pending/confirmed) never exceed bag_capacity, even for staff bookings; shipments need bag_only_enabled.
--       Existing trips and bookings are unaffected (bags default to 0 and a booking with 0 bags is never checked).
-- NOT DONE HERE: copying route defaults into new trips (Phase 2, app layer), customer/staff RPCs (Phases 3-4). Shipments have no client writes.
-- ROLLBACK: drop table bag_shipments; drop function app_private.bag_capacity_guard(), app_private.bag_shipment_guard();
--           alter table bookings drop column bags_count; alter table trips/routes drop the four bag columns each; restore the trips column grants.
set search_path = public, extensions;

alter table routes
  add column bag_capacity smallint not null default 0 check (bag_capacity >= 0),
  add column max_bags_per_passenger smallint not null default 0 check (max_bags_per_passenger >= 0),
  add column bag_only_enabled boolean not null default false,
  add column bag_only_price numeric(12,2) check (bag_only_price >= 0),
  add constraint routes_bag_only_priced check (not bag_only_enabled or bag_only_price is not null);

alter table trips
  add column bag_capacity smallint not null default 0 check (bag_capacity >= 0),
  add column max_bags_per_passenger smallint not null default 0 check (max_bags_per_passenger >= 0),
  add column bag_only_enabled boolean not null default false,
  add column bag_only_price numeric(12,2) check (bag_only_price >= 0),
  add constraint trips_bag_only_priced check (not bag_only_enabled or bag_only_price is not null);

-- trips use column-level grants: staff may write the bag settings like the other trip fields
grant insert (bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) on trips to authenticated;
grant update (bag_capacity, max_bags_per_passenger, bag_only_enabled, bag_only_price) on trips to authenticated;

alter table bookings add column bags_count smallint not null default 0 check (bags_count >= 0);

create table bag_shipments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  reference text not null default 'BG-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
  trip_id uuid not null,
  customer_id uuid not null,
  bags_count smallint not null check (bags_count > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  total_amount numeric(12,2) not null,
  currency char(3) not null,
  sender_name text not null check (length(btrim(sender_name)) between 1 and 120),
  sender_phone text not null check (sender_phone ~ '^\+[1-9][0-9]{6,14}$'),
  receiver_name text not null check (length(btrim(receiver_name)) between 1 and 120),
  receiver_phone text not null check (receiver_phone ~ '^\+[1-9][0-9]{6,14}$'),
  pickup_stop_id uuid not null,
  dropoff_stop_id uuid not null,
  status text not null default 'pending' check (status in ('pending','confirmed','rejected','cancelled','delivered')),
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (company_id, id),
  unique (company_id, reference),
  constraint bag_shipments_trip_fk foreign key (company_id, trip_id) references trips(company_id, id) on delete restrict,
  constraint bag_shipments_customer_fk foreign key (company_id, customer_id) references customers(company_id, id) on delete restrict,
  constraint bag_shipments_pickup_fk foreign key (company_id, pickup_stop_id) references route_stops(company_id, id) on delete restrict,
  constraint bag_shipments_dropoff_fk foreign key (company_id, dropoff_stop_id) references route_stops(company_id, id) on delete restrict,
  constraint bag_shipments_stops_differ check (pickup_stop_id <> dropoff_stop_id),
  constraint bag_shipments_total_matches check (total_amount = unit_price * bags_count)
);
create index bag_shipments_trip_idx on bag_shipments(company_id, trip_id);
create index bag_shipments_customer_idx on bag_shipments(company_id, customer_id);
create index bag_shipments_status_idx on bag_shipments(company_id, status);

-- bags already committed on a trip: passenger bags + shipment bags that are pending or confirmed
create function app_private.trip_bags_used(p_trip uuid) returns integer
language sql stable security definer set search_path = '' as $$
  select coalesce((select sum(b.bags_count) from public.bookings b where b.trip_id = p_trip and b.status in ('pending','confirmed')), 0)
       + coalesce((select sum(s.bags_count) from public.bag_shipments s where s.trip_id = p_trip and s.status in ('pending','confirmed')), 0)
$$;
revoke all on function app_private.trip_bags_used(uuid) from public, anon, authenticated;

-- passenger bags: per-passenger limit and trip capacity. The trip row is locked so two concurrent bookings cannot both take the last space.
create function app_private.bag_capacity_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare t record; used integer;
begin
  if new.bags_count = 0 or new.status not in ('pending','confirmed') then return new; end if;
  select bag_capacity, max_bags_per_passenger into t from public.trips where id = new.trip_id and company_id = new.company_id for update;
  if new.bags_count > t.max_bags_per_passenger * new.seats_count then
    raise exception 'too many bags for this trip' using errcode = 'P0001';
  end if;
  used := app_private.trip_bags_used(new.trip_id);
  if tg_op = 'UPDATE' and old.status in ('pending','confirmed') then used := used - old.bags_count; end if;
  if used + new.bags_count > t.bag_capacity then
    raise exception 'no bag space left on this trip' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger bookings_bag_capacity before insert or update of bags_count, status, trip_id, seats_count on bookings
  for each row execute function app_private.bag_capacity_guard();

-- shipments: the trip must offer bag-only transport, stops belong to its route, and the bags must fit
create function app_private.bag_shipment_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare t record; used integer;
begin
  select route_id, bag_capacity, bag_only_enabled into t from public.trips where id = new.trip_id and company_id = new.company_id for update;
  if tg_op = 'INSERT' and not t.bag_only_enabled then
    raise exception 'bag-only transport is not offered on this trip' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.route_stops rs where rs.id in (new.pickup_stop_id, new.dropoff_stop_id) and (rs.company_id <> new.company_id or rs.route_id <> t.route_id)) then
    raise exception 'stops must belong to the trip route' using errcode = 'P0001';
  end if;
  used := app_private.trip_bags_used(new.trip_id);
  if tg_op = 'UPDATE' and old.status in ('pending','confirmed') then used := used - old.bags_count; end if;
  if new.status in ('pending','confirmed') and used + new.bags_count > t.bag_capacity then
    raise exception 'no bag space left on this trip' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger bag_shipments_guard before insert or update of bags_count, status, trip_id, pickup_stop_id, dropoff_stop_id on bag_shipments
  for each row execute function app_private.bag_shipment_guard();

create trigger "000_tenant_guard" before insert or update on bag_shipments for each row execute function app_private.tenant_guard();
create trigger set_updated_at before update on bag_shipments for each row execute function app_private.set_updated_at();

alter table bag_shipments enable row level security;
revoke all on bag_shipments from public, anon, authenticated;
grant select on bag_shipments to authenticated;
create policy tenant_select on bag_shipments for select to authenticated using (app_private.has_permission(company_id, 'bookings.read'));
create policy platform_select on bag_shipments for select to authenticated using (app_private.is_platform_user());
