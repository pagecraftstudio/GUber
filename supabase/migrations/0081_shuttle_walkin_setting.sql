-- 0081: Continuous Shuttle - walk-ins respect the service's allow_walk_in setting. Builds on 0074-0080. No table, trigger or new function.
--
-- WHY
--   shuttle_services.allow_walk_in is copied into the day's config snapshot when the day starts (0075), but shuttle_add_walk_in (0079) never read it:
--   a service with walk-ins switched off still accepted them through the RPC, and the screens had no way to know.
--
-- WHAT CHANGES (three functions replaced with their previous bodies plus one line each)
--   shuttle_add_walk_in        refuses with 23514 'walk-ins are not allowed for this service' unless the DAY's snapshot says true. Fail closed: a missing
--                              key counts as not allowed. An idempotent replay of a walk-in that already exists is still answered (the check sits after it).
--   shuttle_requests_board     the day object gains allow_walk_in (boolean).
--   shuttle_vehicle_detail     the session object gains walk_in_allowed (boolean).
--   The snapshot rule: changing the service setting affects the NEXT day started, not a day already open (same as the request TTL).
--
-- ROLLBACK: re-create the three functions from 0079, 0080 and 0076.
-- RUNNER NOTE: apply before deploying the code that reads allow_walk_in / walk_in_allowed.
set search_path = public, extensions;

create or replace function public.shuttle_add_walk_in(p_session uuid, p_to_pos integer, p_seats integer, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_s public.shuttle_vehicle_sessions; v_run public.shuttle_runs; v_day public.shuttle_operating_days;
  v_visit public.shuttle_station_visits; v_old public.shuttle_bookings; v_n integer; v_free integer; v_rows integer; v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or p_seats is null or p_seats not between 1 and 20 or p_to_pos is null then raise exception 'invalid input' using errcode = '22023'; end if;
  v_s := app_private.shuttle_lock_session(p_session);                                           -- day (share) -> session
  if v_s.id is null or not (app_private.has_permission(v_s.company_id, 'shuttle.operate')
       or (app_private.has_permission(v_s.company_id, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_s.company_id, v_s.id))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.walkin');
  select * into v_run from public.shuttle_runs r where r.id = v_s.current_run_id for update;      -- -> run
  select * into v_day from public.shuttle_operating_days d where d.id = v_s.day_id;

  select * into v_old from public.shuttle_bookings b where b.company_id = v_s.company_id and b.request_key = v_key;
  if found then
    if v_old.source <> 'walk_in' or v_old.day_id <> v_s.day_id then raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    return jsonb_build_object('outcome', 'confirmed', 'booking_id', v_old.id, 'status', v_old.status, 'seats', v_old.seats, 'from_pos', v_old.from_pos, 'to_pos', v_old.to_pos, 'replayed', true);
  end if;

  if v_day.status <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if coalesce(v_day.config ->> 'allow_walk_in', 'false') <> 'true' then raise exception 'walk-ins are not allowed for this service' using errcode = '23514'; end if;
  if v_s.state <> 'loading' then raise exception 'walk-ins are only possible while the bus is loading' using errcode = '23514'; end if;
  select * into v_visit from public.shuttle_station_visits v where v.session_id = v_s.id and v.run_id = v_run.id and v.station_idx = v_s.station_idx;
  if not found or v_visit.loading_closed_at is not null then raise exception 'loading is closed' using errcode = '23514'; end if;
  v_n := jsonb_array_length(v_day.stations);
  if p_to_pos <= v_s.station_idx or p_to_pos > v_n - 1 then raise exception 'invalid destination' using errcode = '22023'; end if;

  select min(g.capacity - g.confirmed_seats), count(*) into v_free, v_rows from public.shuttle_run_segments g
   where g.run_id = v_run.id and g.seg_idx >= v_s.station_idx and g.seg_idx < p_to_pos;
  if v_rows <> p_to_pos - v_s.station_idx then raise exception 'segment rows missing for run' using errcode = '55000'; end if;
  if v_free < p_seats then
    return jsonb_build_object('outcome', 'no_capacity', 'free_seats', v_free, 'seats', p_seats, 'replayed', false);
  end if;

  insert into public.shuttle_bookings (company_id, day_id, run_id, from_pos, to_pos, seats, status, source, request_key, decided_at, decided_by)
  values (v_s.company_id, v_s.day_id, v_run.id, v_s.station_idx, p_to_pos, p_seats, 'confirmed', 'walk_in', v_key, now(), auth.uid()) returning id into v_id;
  perform app_private.shuttle_apply_segments(v_run.id, v_s.station_idx, p_to_pos, p_seats, 1);   -- the one writer; tickets come from the trigger
  perform app_private.shuttle_log(v_s.company_id, v_s.day_id, v_s.id, 'booking.walk_in',
    jsonb_build_object('booking_id', v_id, 'run_id', v_run.id, 'seats', p_seats, 'from_pos', v_s.station_idx, 'to_pos', p_to_pos));
  perform app_private.write_audit('company_user', v_s.company_id, 'shuttle_booking.walk_in', 'shuttle_booking', v_id,
    jsonb_build_object('run_id', v_run.id, 'seats', p_seats, 'from_pos', v_s.station_idx, 'to_pos', p_to_pos));
  return jsonb_build_object('outcome', 'confirmed', 'booking_id', v_id, 'status', 'confirmed', 'seats', p_seats, 'from_pos', v_s.station_idx, 'to_pos', p_to_pos,
    'from_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, v_s.station_idx), 'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, p_to_pos), 'replayed', false);
end $$;

create or replace function public.shuttle_requests_board(p_service_id uuid, p_date date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_svc public.shuttle_services%rowtype; v_tz text; v_date date; d public.shuttle_operating_days%rowtype; x record; g record;
  v_phone boolean; v_n integer; v_runs jsonb := '[]'::jsonb; v_hops jsonb; v_bk jsonb; i integer; v_pending integer := 0; v_req integer;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into v_svc from public.shuttle_services s where s.id = p_service_id;
  if not found or not app_private.has_permission(v_svc.company_id, 'shuttle.read') then raise exception 'service not found' using errcode = 'P0002'; end if;
  v_phone := app_private.has_permission(v_svc.company_id, 'customers.read');
  select coalesce(cs.timezone, 'UTC') into v_tz from public.company_settings cs where cs.company_id = v_svc.company_id;
  v_date := coalesce(p_date, (now() at time zone coalesce(v_tz, 'UTC'))::date);
  select * into d from public.shuttle_operating_days z where z.service_id = p_service_id and z.service_date = v_date and z.status <> 'cancelled';
  if not found then return jsonb_build_object('service_date', v_date, 'day', null, 'runs', '[]'::jsonb, 'pending', 0); end if;
  v_n := jsonb_array_length(d.stations);

  for x in select r.id as run_id, r.run_no, r.direction, r.status as run_status, s.id as session_id, s.state, s.station_idx, s.capacity,
                  b.plate_number as plate, dr.full_name as driver_name
             from public.shuttle_runs r
             join public.shuttle_vehicle_sessions s on s.company_id = r.company_id and s.id = r.session_id
             join public.buses b on b.company_id = s.company_id and b.id = s.vehicle_id
             join public.drivers dr on dr.company_id = s.company_id and dr.id = s.current_driver_id
            where r.day_id = d.id order by r.run_no loop
    select * into g from app_private.shuttle_run_gate(x.run_id);
    v_hops := '[]'::jsonb;
    for i in 0 .. v_n - 2 loop
      v_hops := v_hops || (select jsonb_build_object('pos', i, 'from_name', app_private.shuttle_station_name(d.stations, x.direction, i),
                                                     'to_name', app_private.shuttle_station_name(d.stations, x.direction, i + 1),
                                                     'free', greatest(sg.capacity - sg.confirmed_seats, 0), 'taken', sg.confirmed_seats)
                             from public.shuttle_run_segments sg where sg.run_id = x.run_id and sg.seg_idx = i);
    end loop;
    v_bk := app_private.shuttle_run_bookings_json(x.run_id, v_phone);
    select count(*) into v_req from jsonb_array_elements(v_bk) e where e ->> 'status' = 'requested';
    v_pending := v_pending + v_req;
    v_runs := v_runs || jsonb_build_object('run_id', x.run_id, 'run_no', x.run_no, 'direction', x.direction, 'run_status', x.run_status,
      'session_id', x.session_id, 'bus_state', x.state, 'plate', x.plate, 'driver_name', x.driver_name, 'capacity', x.capacity,
      'current_pos', x.station_idx, 'current_name', app_private.shuttle_station_name(d.stations, x.direction, x.station_idx),
      'accepting', g.reason is null, 'reason', g.reason, 'first_pos', g.first_pos, 'pending', v_req, 'hops', v_hops, 'bookings', v_bk);
  end loop;
  return jsonb_build_object('service_date', v_date,
    'day', jsonb_build_object('id', d.id, 'status', d.status, 'service_name', d.config ->> 'name', 'request_ttl_minutes', coalesce((d.config ->> 'request_ttl_minutes')::integer, 20),
      'allow_walk_in', coalesce(d.config ->> 'allow_walk_in', 'false') = 'true'),
    'runs', v_runs, 'pending', v_pending, 'can_see_phone', v_phone);
end $$;

create or replace function public.shuttle_vehicle_detail(p_session uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_s public.shuttle_vehicle_sessions; v_run public.shuttle_runs; v_day public.shuttle_operating_days; v_n integer;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into v_s from public.shuttle_vehicle_sessions s where s.id = p_session;
  if not found or not app_private.has_permission(v_s.company_id, 'shuttle.read') then raise exception 'session not found' using errcode = 'P0002'; end if;
  select * into v_run from public.shuttle_runs r where r.id = v_s.current_run_id;
  select * into v_day from public.shuttle_operating_days d where d.id = v_s.day_id;
  v_n := jsonb_array_length(v_day.stations);
  return jsonb_build_object(
    'session', jsonb_build_object('id', v_s.id, 'state', v_s.state, 'station_pos', v_s.station_idx, 'capacity', v_s.capacity, 'out_of_service_from', v_s.out_of_service_from,
      'day_id', v_day.id, 'day_status', v_day.status, 'service_date', v_day.service_date,
      'walk_in_allowed', coalesce(v_day.config ->> 'allow_walk_in', 'false') = 'true',
      'station_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, v_s.station_idx),
      'bus_id', v_s.vehicle_id, 'plate', (select b.plate_number from public.buses b where b.id = v_s.vehicle_id),
      'driver_id', v_s.current_driver_id, 'driver_name', (select d.full_name from public.drivers d where d.id = v_s.current_driver_id)),
    'run', jsonb_build_object('id', v_run.id, 'run_no', v_run.run_no, 'direction', v_run.direction, 'status', v_run.status),
    'stations', (select jsonb_agg(app_private.shuttle_station_name(v_day.stations, v_run.direction, g) order by g) from generate_series(0, v_n - 1) g),
    'visit', (select jsonb_build_object('id', v.id, 'station_pos', v.station_idx, 'arrived_at', v.arrived_at, 'loading_started_at', v.loading_started_at,
                'loading_closed_at', v.loading_closed_at, 'late_recorded', v.late_recorded)
              from public.shuttle_station_visits v where v.session_id = v_s.id and v.run_id = v_run.id and v.station_idx = v_s.station_idx),
    'leg', (select jsonb_build_object('id', l.id, 'seq', l.seq, 'from_pos', l.from_station_idx, 'to_pos', l.to_station_idx, 'departed_at', l.departed_at,
                'overdue', l.overdue_flagged_at is not null) from public.shuttle_legs l where l.session_id = v_s.id and l.status = 'in_transit'),
    'legs', coalesce((select jsonb_agg(x order by x.seq desc) from (
      select l.seq, l.status, l.departed_at, l.arrived_at, r.run_no, r.direction, l.from_station_idx as from_pos, l.to_station_idx as to_pos,
             app_private.shuttle_station_name(v_day.stations, r.direction, l.from_station_idx) as from_name,
             app_private.shuttle_station_name(v_day.stations, r.direction, l.to_station_idx) as to_name
      from public.shuttle_legs l join public.shuttle_runs r on r.id = l.run_id where l.session_id = v_s.id order by l.seq desc limit 30) x), '[]'::jsonb),
    'events', coalesce((select jsonb_agg(y order by y.at desc) from (
      select e.kind, e.recorded_at as at, e.actor_role, e.payload ->> 'reason' as reason
      from public.shuttle_events e where e.session_id = v_s.id order by e.recorded_at desc, e.id desc limit 30) y), '[]'::jsonb));
end $$;
