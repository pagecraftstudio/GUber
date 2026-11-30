-- 0085: Continuous Shuttle S5d - the driver's own list of live sessions. Builds on 0074-0084.
--
-- WHY   A driver holds shuttle.drive only. They have no shuttle.read, so RLS hides every shuttle table from them and they had no way to find the session
--       they are driving; the S5 RPCs all take a session id. This one read answers "which buses am I driving now".
-- WHAT  public.shuttle_my_driver_sessions() -> jsonb array (0..10): sessions that are not completed, on an OPEN day, whose CURRENT driver is the caller
--       (the same rule as is_my_shuttle_driver) and where the caller still holds shuttle.drive in that company.
--       Fields only: session_id, state, station_pos, station_name, direction, capacity, plate, service_name, service_date, company_name, run_id.
--       No other driver, no customer, no phone, no money. Newest day first.
-- RULES * No argument: the caller is auth.uid(), the company comes from the rows. Not callable by anon. A staff member who is not the driver of any bus gets [].
--       * A swapped-out driver stops seeing the bus the moment current_driver_id changes (0076 swap), a driver set to inactive sees nothing (is_my_driver).
-- NOT HERE: anything that changes data. Screens are S5e.
-- ROLLBACK: drop function public.shuttle_my_driver_sessions();
-- RUNNER NOTE: apply before deploying the driver screens (S5e).
set search_path = public, extensions;

create function public.shuttle_my_driver_sessions() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select coalesce(jsonb_agg(x.j order by x.service_date desc, x.created_at desc), '[]'::jsonb) into v from (
    select d.service_date, s.created_at, jsonb_build_object(
      'session_id', s.id, 'state', s.state, 'station_pos', s.station_idx,
      'station_name', app_private.shuttle_station_name(d.stations, coalesce(r.direction, 'forward'), s.station_idx),
      'direction', r.direction, 'capacity', s.capacity, 'plate', b.plate_number, 'service_name', sv.name, 'service_date', d.service_date,
      'company_name', c.name, 'run_id', s.current_run_id) as j
    from public.shuttle_vehicle_sessions s
    join public.shuttle_operating_days d on d.id = s.day_id and d.status = 'open'
    join public.shuttle_services sv on sv.id = d.service_id
    join public.buses b on b.id = s.vehicle_id
    join public.companies c on c.id = s.company_id
    left join public.shuttle_runs r on r.id = s.current_run_id
    where s.state <> 'completed'
      and app_private.is_my_driver(s.company_id, s.current_driver_id)
      and app_private.has_permission(s.company_id, 'shuttle.drive')
    order by d.service_date desc, s.created_at desc limit 10) x;
  return v;
end $$;

revoke all on function public.shuttle_my_driver_sessions() from public, anon;
grant execute on function public.shuttle_my_driver_sessions() to authenticated;
