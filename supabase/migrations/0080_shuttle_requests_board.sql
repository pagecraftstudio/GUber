-- 0080: Continuous Shuttle, slice S4d - the staff REQUESTS BOARD (read side only). Builds on 0074-0079. No table, trigger, writer or existing function is touched.
--
-- WHAT THIS ADDS
--   shuttle_requests_board(service, date)   for a service day: every run with its bus, the free seats per hop, and its bookings. Requests carry a
--                                           CAPACITY PREVIEW (free seats on the booking's own span, "fits" yes/no, "can still board" yes/no) so staff see
--                                           before pressing Confirm whether it would be refused. Oldest request first.
--   shuttle_run_bookings(run)               the bookings of ONE run in the same shape (the vehicle screen).
--   app_private.shuttle_run_bookings_json   the shared builder.
--
-- RULES
--   * shuttle.read. The company comes from the service / run row, never from the caller. Unknown and not-yours look the same (P0002).
--   * A customer's PHONE is included only for callers who also hold customers.read; everyone else sees the name only. Walk-ins have no customer:
--     customer_name is null and source says walk_in.
--   * "who decided" is the profile name of the person who confirmed, rejected or cancelled, with the time. This is what the screen shows to the
--     second person who pressed a button on an already processed request.
--   * The preview is a HINT for the human. The real decision is still taken inside shuttle_decide_booking under the run lock.
--   * Closed bookings (anything but requested / confirmed / boarded) are capped at the 100 most recent per run so the answer stays small.
--
-- ROLLBACK: drop function public.shuttle_run_bookings(uuid), public.shuttle_requests_board(uuid, date), app_private.shuttle_run_bookings_json(uuid, boolean);
-- RUNNER NOTE: apply before deploying any code that calls these RPCs.
set search_path = public, extensions;

create function app_private.shuttle_run_bookings_json(p_run uuid, p_phone boolean) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r public.shuttle_runs%rowtype; d public.shuttle_operating_days%rowtype; g record; v_out jsonb;
begin
  select * into r from public.shuttle_runs x where x.id = p_run;
  if not found then return '[]'::jsonb; end if;
  select * into d from public.shuttle_operating_days x where x.id = r.day_id;
  select * into g from app_private.shuttle_run_gate(p_run);
  select coalesce(jsonb_agg(x.j order by x.grp, x.sort_ts, x.id), '[]'::jsonb) into v_out from (
    select b.id,
           case when b.status = 'requested' then 0 when b.status in ('confirmed', 'boarded') then 1 else 2 end as grp,
           case when b.status in ('requested') then extract(epoch from b.requested_at)
                else -extract(epoch from greatest(b.requested_at, coalesce(b.decided_at, b.requested_at), coalesce(b.cancelled_at, b.requested_at))) end as sort_ts,
           jsonb_build_object(
             'id', b.id, 'status', b.status, 'source', b.source, 'seats', b.seats, 'from_pos', b.from_pos, 'to_pos', b.to_pos,
             'from_name', app_private.shuttle_station_name(d.stations, r.direction, b.from_pos),
             'to_name', app_private.shuttle_station_name(d.stations, r.direction, b.to_pos),
             'customer_name', c.full_name, 'customer_phone', case when p_phone then c.phone end,
             'requested_at', b.requested_at, 'expires_at', b.expires_at, 'decided_at', b.decided_at, 'cancelled_at', b.cancelled_at,
             'decided_by_name', pd.full_name, 'cancelled_by_name', pc.full_name,
             'free_on_span', sp.free, 'fits', coalesce(sp.free >= b.seats, false),
             'can_board', (g.reason is null and b.from_pos >= g.first_pos),
             'live_tickets', (select count(*) from public.shuttle_tickets t where t.booking_id = b.id and t.status <> 'void')) as j
    from public.shuttle_bookings b
    left join public.customers c on c.company_id = b.company_id and c.id = b.customer_id
    left join public.profiles pd on pd.id = b.decided_by
    left join public.profiles pc on pc.id = b.cancelled_by
    cross join lateral (select min(sg.capacity - sg.confirmed_seats) as free from public.shuttle_run_segments sg
                         where sg.run_id = b.run_id and sg.seg_idx >= b.from_pos and sg.seg_idx < b.to_pos) sp
    where b.run_id = p_run
      and (b.status in ('requested', 'confirmed', 'boarded')
           or b.id in (select z.id from public.shuttle_bookings z where z.run_id = p_run and z.status not in ('requested', 'confirmed', 'boarded')
                        order by greatest(z.requested_at, coalesce(z.decided_at, z.requested_at), coalesce(z.cancelled_at, z.requested_at)) desc limit 100))) x;
  return v_out;
end $$;
revoke all on function app_private.shuttle_run_bookings_json(uuid, boolean) from public, anon, authenticated;

create function public.shuttle_run_bookings(p_run_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_company uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select r.company_id into v_company from public.shuttle_runs r where r.id = p_run_id;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.read') then raise exception 'run not found' using errcode = 'P0002'; end if;
  return app_private.shuttle_run_bookings_json(p_run_id, app_private.has_permission(v_company, 'customers.read'));
end $$;

create function public.shuttle_requests_board(p_service_id uuid, p_date date default null) returns jsonb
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
    'day', jsonb_build_object('id', d.id, 'status', d.status, 'service_name', d.config ->> 'name', 'request_ttl_minutes', coalesce((d.config ->> 'request_ttl_minutes')::integer, 20)),
    'runs', v_runs, 'pending', v_pending, 'can_see_phone', v_phone);
end $$;

revoke all on function public.shuttle_run_bookings(uuid), public.shuttle_requests_board(uuid, date) from public, anon;
grant execute on function public.shuttle_run_bookings(uuid), public.shuttle_requests_board(uuid, date) to authenticated;
