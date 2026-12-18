-- 0122 staff_trip_bag_room: what the staff New booking form shows next to the Bags field (max per seat, bags left).
-- Staff may book trips that are not public, which public_trip_bag_info (public trips only) would hide, so this is gated by bookings.write
-- on the trip's own company instead. Read-only; the 0113 triggers remain the only enforcement. Authenticated only.
-- ROLLBACK: drop function public.staff_trip_bag_room(uuid[]);
create function public.staff_trip_bag_room(p_trip_ids uuid[])
returns table (trip_id uuid, max_bags_per_passenger smallint, bags_left integer)
language sql stable security definer set search_path = '' as $$
  select t.id, t.max_bags_per_passenger, greatest(t.bag_capacity - app_private.trip_bags_used(t.id), 0)
  from public.trips t
  where t.id = any ((select coalesce(p_trip_ids, '{}'::uuid[]))[1:100])
    and app_private.has_permission(t.company_id, 'bookings.write')
$$;
revoke all on function public.staff_trip_bag_room(uuid[]) from public, anon;
grant execute on function public.staff_trip_bag_room(uuid[]) to authenticated;
