-- S5e: the driver's walk-in picker needs the NAME of each station ahead. free_ahead gains to_pos and to_name (segment i runs from station i to i+1).
-- ROLLBACK: re-create public.shuttle_driver_manifest(uuid) from its 0083 definition (create or replace); the screens ignore the extra keys either way.
-- Same function otherwise (same permission and driver binding, no phone). create or replace keeps the existing grants.
create or replace function public.shuttle_driver_manifest(p_session uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  s public.shuttle_vehicle_sessions%rowtype; v_run public.shuttle_runs%rowtype; v_day public.shuttle_operating_days%rowtype; v_n integer;
  v_aboard jsonb; v_here jsonb; v_next jsonb; v_free jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into s from public.shuttle_vehicle_sessions x where x.id = p_session;
  if not found or not (app_private.has_permission(s.company_id, 'shuttle.read')
       or (app_private.has_permission(s.company_id, 'shuttle.drive') and app_private.is_my_shuttle_driver(s.company_id, s.id))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  select * into v_run from public.shuttle_runs r where r.id = s.current_run_id;
  select * into v_day from public.shuttle_operating_days d where d.id = s.day_id;
  v_n := jsonb_array_length(v_day.stations);

  select coalesce(jsonb_agg(jsonb_build_object('boarding_id', d.id, 'booking_id', b.id, 'ticket_index', t.ticket_index, 'name', coalesce(c.full_name, 'Walk-in'),
           'from_pos', b.from_pos, 'to_pos', b.to_pos,
           'from_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, b.from_pos), 'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, b.to_pos),
           'due_here', b.to_pos = s.station_idx) order by b.to_pos, d.boarded_at, d.id), '[]'::jsonb) into v_aboard
    from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id join public.shuttle_tickets t on t.id = d.ticket_id
    left join public.customers c on c.id = b.customer_id
   where d.session_id = s.id and d.run_id = s.current_run_id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);

  -- seats that still have to board at THIS station (loading only): a valid ticket of a confirmed or boarded booking that starts here
  select coalesce(jsonb_agg(jsonb_build_object('booking_id', b.id, 'name', coalesce(c.full_name, 'Walk-in'), 'seats', b.seats,
           'boarded_seats', (select count(*) from public.shuttle_boardings d where d.booking_id = b.id), 'to_pos', b.to_pos,
           'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, b.to_pos)) order by b.to_pos, b.id), '[]'::jsonb) into v_here
    from public.shuttle_bookings b left join public.customers c on c.id = b.customer_id
   where s.state = 'loading' and b.run_id = s.current_run_id and b.from_pos = s.station_idx and b.status in ('confirmed', 'boarded')
     and exists (select 1 from public.shuttle_tickets t where t.booking_id = b.id and t.status = 'valid');

  select coalesce(jsonb_agg(jsonb_build_object('pos', q.to_pos, 'name', app_private.shuttle_station_name(v_day.stations, v_run.direction, q.to_pos), 'seats', q.n) order by q.to_pos), '[]'::jsonb) into v_next
    from (select b.to_pos, count(*) as n from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id
           where d.session_id = s.id and d.run_id = s.current_run_id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id) group by b.to_pos) q;

  select coalesce(jsonb_agg(jsonb_build_object('from_pos', g.seg_idx, 'to_pos', g.seg_idx + 1, 'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, g.seg_idx + 1), 'free', greatest(g.capacity - g.confirmed_seats, 0)) order by g.seg_idx), '[]'::jsonb) into v_free
    from public.shuttle_run_segments g where g.run_id = s.current_run_id and g.seg_idx >= s.station_idx;

  return jsonb_build_object('session', jsonb_build_object('id', s.id, 'state', s.state, 'pos', s.station_idx, 'capacity', s.capacity, 'run_id', s.current_run_id, 'direction', v_run.direction,
      'station_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, s.station_idx), 'is_last_station', s.station_idx >= v_n - 1),
    'aboard', v_aboard, 'aboard_count', jsonb_array_length(v_aboard), 'boarding_here', v_here, 'alighting_by_station', v_next, 'free_ahead', v_free);
end $$;
