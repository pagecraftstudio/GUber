-- 0114: bags, Phase 2 (company side). Requires 0113.
-- 1. A new trip takes its route's bag settings when the insert leaves all four at their defaults (covers every insert path: form, templates,
--    round-trip RPC). It is a snapshot: later route changes never touch existing trips. Trips are changed afterwards with a normal update.
--    Limit: a trip deliberately created with "no bags" on a route that offers bags is filled from the route; the company then edits the trip.
-- 2. set_bag_shipment_status: the company confirms, rejects, delivers or cancels a bag-only request. Company comes from the row, not the client.
-- ROLLBACK: drop trigger trips_bag_defaults on trips; drop function app_private.trips_bag_defaults(), public.set_bag_shipment_status(uuid, text);
set search_path = public, extensions;

create function app_private.trips_bag_defaults() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.bag_capacity = 0 and new.max_bags_per_passenger = 0 and not new.bag_only_enabled and new.bag_only_price is null then
    select r.bag_capacity, r.max_bags_per_passenger, r.bag_only_enabled, r.bag_only_price
      into new.bag_capacity, new.max_bags_per_passenger, new.bag_only_enabled, new.bag_only_price
      from public.routes r where r.id = new.route_id and r.company_id = new.company_id;
  end if;
  return new;
end $$;
create trigger trips_bag_defaults before insert on trips for each row execute function app_private.trips_bag_defaults();

create function public.set_bag_shipment_status(p_id uuid, p_status text) returns text
language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select id, company_id, status into s from public.bag_shipments where id = p_id for update;
  -- same answer for "no such shipment" and "someone else's shipment"
  if not found or not app_private.has_permission(s.company_id, 'bookings.write') then
    raise exception 'shipment not found' using errcode = 'P0002';
  end if;
  if not ((s.status = 'pending' and p_status in ('confirmed','rejected','cancelled'))
       or (s.status = 'confirmed' and p_status in ('delivered','cancelled'))) then
    raise exception 'invalid shipment status change' using errcode = 'P0001';
  end if;
  update public.bag_shipments set status = p_status where id = p_id;
  return p_status;
end $$;
revoke all on function public.set_bag_shipment_status(uuid, text) from public, anon;
grant execute on function public.set_bag_shipment_status(uuid, text) to authenticated;
