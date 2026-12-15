-- 0110: public_trip_card_info(uuid[]): what a marketplace trip card shows beyond the search row: the vehicle, the driver's FIRST NAME, and the stop count.
-- Same eligibility as public_trip_stops (app_private.is_trip_public + live subscription), so a hidden or expired trip returns no row.
-- Exposed on purpose: bus make, model and year (no plate, no notes); driver first name only (no phone, licence, photo or full name); active stops count.
-- Not exposed: anything about a driver or bus of a trip that is not public. At most 100 ids per call; a null or empty array returns nothing.
-- No table or existing function changes. ROLLBACK: drop function public.public_trip_card_info(uuid[]);
create or replace function public.public_trip_card_info(p_trip_ids uuid[])
returns table (trip_id uuid, bus_make text, bus_model text, bus_year smallint, driver_first_name text, stop_count integer)
language sql stable security definer set search_path = '' as $$
  select t.id, b.make, b.model, b.year,
         case when d.status = 'active' then nullif(split_part(btrim(d.full_name), ' ', 1), '') end,
         (select count(*)::integer from public.route_stops rs
           where rs.company_id = t.company_id and rs.route_id = t.route_id and rs.is_active)
  from public.trips t
  left join public.buses b   on b.company_id = t.company_id and b.id = t.bus_id
  left join public.drivers d on d.company_id = t.company_id and d.id = t.driver_id
  where t.id = any ((select coalesce(p_trip_ids, '{}'::uuid[]))[1:100])
    and app_private.is_trip_public(t.id) and app_private.has_live_subscription(t.company_id)
$$;
revoke all on function public.public_trip_card_info(uuid[]) from public;
grant execute on function public.public_trip_card_info(uuid[]) to anon, authenticated;
