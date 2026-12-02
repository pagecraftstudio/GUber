-- 0091: Continuous Shuttle S7c (SQL) - emergency halt of a bus IN TRANSIT and its resume on a replacement bus. Builds on 0074-0090.
-- ROLLBACK (only while no halt happened): drop function public.shuttle_resume_after_halt(uuid, uuid, text, text), public.shuttle_emergency_halt(uuid, text, text);
--   drop trigger shuttle_halt_guard on public.shuttle_vehicle_sessions; drop function app_private.shuttle_halt_guard();
--   re-create the old check on out_of_service_from (in ('ready','arrived')). After a halt the 'halted' value and the continuation legs are history: do not roll back.
--
-- WHY TWO FUNCTIONS, AND WHY NOT shuttle_replace_vehicle (0090): that one mirrors a session standing at a STATION (ready | loading | arrived) and creates a station visit.
--   A bus broken between two stations has no visit to mirror; it has an interrupted leg to CONTINUE. Different shape, so a separate function. 0090 stays untouched.
--
-- HALT (plan s13, S-D9). Permission shuttle.config (owner, manager) = "manager only". State in_transit of an OPEN day. One transaction, day (share) -> session -> leg:
--   the in-transit leg becomes 'interrupted' (arrived_at stays null), the session becomes out_of_service with out_of_service_from = 'halted'. NOTHING else moves: bookings, tickets,
--   boardings and segment counters are untouched (the passengers are still on that bus, their seats are still held). Bus and driver stay assigned until the resume.
--   Outcomes: halted | already_halted (second key) | not_in_transit (the bus arrived first, answer carries its state; use the normal swap then). Wrong shape stays an error.
-- RESUME. Permission shuttle.config. Session must be out_of_service + halted, day open. Same bus rules as 0090 (active, not the same, no live shuttle session, no scheduled trip
--   in the window), same capacity rule (every segment from the leg's FROM station on: confirmed_seats <= new capacity; else outcome no_capacity + overloaded segments and bookings,
--   NOTHING written, the session stays halted). Success, one transaction: old session -> completed (the aboard guard is exempt for THIS run only, flag app.shuttle_swap_run),
--   NEW session on the new bus with the SAME driver, SAME run, state in_transit, station = the leg's from station; assignment row; run -> new session; segment capacity rewritten;
--   old.replaced_by_session_id set; a NEW leg (same from/to hop, seq 1 of the new session, new bus + driver snapshot, continuation_of_leg_id = the interrupted leg,
--   onboard_at_departure copied). The new bus then arrives with the normal shuttle_arrive. Past legs keep the old bus. Tickets are bound to the run: still valid.
--   Outcomes: replaced | no_capacity | already_replaced (second key after success).
-- GUARD: a halted session can only END in 'completed' (by the resume). shuttle_return_to_service, shuttle_end_session, shuttle_set_out_of_service and shuttle_replace_vehicle cannot touch it
--   (the first by the trigger below, the others by their own state checks). shuttle_replace_driver still works on it. Only in_transit -> out_of_service may set 'halted'.
-- SHORTCUTS: a halted session with nobody aboard cannot be closed without a resume (S8: manager "give up" action). The overdue job restarts its clock on the continuation leg.
--   No customer notice (S8). Same driver on resume; change him afterwards with shuttle_replace_driver.
-- EXISTING OBJECTS CHANGED: the check on shuttle_vehicle_sessions.out_of_service_from (one more allowed value); shuttle_session_state_guard() (out_of_service -> completed, halted sessions only).
-- RUNNER NOTE: apply before deploying any code that calls these RPCs.
set search_path = public, extensions;

-- ======================= COLUMN VALUE + GUARD =======================
do $$
declare c text;
begin
  for c in select con.conname from pg_constraint con
            where con.conrelid = 'public.shuttle_vehicle_sessions'::regclass and con.contype = 'c' and pg_get_constraintdef(con.oid) like '%out_of_service_from%' loop
    execute format('alter table public.shuttle_vehicle_sessions drop constraint %I', c);
  end loop;
end $$;
alter table public.shuttle_vehicle_sessions
  add constraint shuttle_sessions_oos_from_check check (out_of_service_from is null or out_of_service_from in ('ready', 'arrived', 'halted'));

-- 0075/0090 state guard + one move: a HALTED session may go out_of_service -> completed (the resume does it; shuttle_halt_guard below keeps every other way out closed)
create or replace function app_private.shuttle_session_state_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.day_id is distinct from old.day_id or new.vehicle_id is distinct from old.vehicle_id then
    raise exception 'shuttle session bus and day cannot change' using errcode = '23514';
  end if;
  if old.replaced_by_session_id is not null and new.replaced_by_session_id is distinct from old.replaced_by_session_id then
    raise exception 'a replaced shuttle session keeps its successor' using errcode = '23514';
  end if;
  if new.state is distinct from old.state and not (old.state = 'out_of_service' and new.state = 'completed' and old.out_of_service_from = 'halted') and not exists (
       select 1 from (values ('ready','loading'), ('loading','in_transit'), ('in_transit','arrived'), ('arrived','loading'),
                             ('ready','completed'), ('loading','completed'), ('arrived','completed'),
                             ('ready','out_of_service'), ('loading','out_of_service'), ('arrived','out_of_service'), ('in_transit','out_of_service'),
                             ('out_of_service','ready'), ('out_of_service','arrived')) v(a, b)
       where v.a = old.state and v.b = new.state) then
    raise exception 'invalid shuttle session transition % -> %', old.state, new.state using errcode = '23514';
  end if;
  return new;
end $$;

create function app_private.shuttle_halt_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.out_of_service_from = 'halted' and old.out_of_service_from is distinct from 'halted' and not (old.state = 'in_transit' and new.state = 'out_of_service') then
    raise exception 'only a shuttle bus in transit can be halted' using errcode = '23514'; end if;
  if old.out_of_service_from = 'halted' and new.state <> 'completed'
     and (new.state is distinct from old.state or new.out_of_service_from is distinct from old.out_of_service_from) then
    raise exception 'a halted shuttle session can only be replaced' using errcode = '23514'; end if;
  return new;
end $$;
revoke all on function app_private.shuttle_halt_guard() from public, anon, authenticated;
create trigger shuttle_halt_guard before update on public.shuttle_vehicle_sessions for each row execute function app_private.shuttle_halt_guard();

-- ======================= HALT =======================
create function public.shuttle_emergency_halt(p_session uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, ''));
  v_company uuid; s public.shuttle_vehicle_sessions%rowtype; v_leg public.shuttle_legs%rowtype; v_res jsonb; v_aboard bigint;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or length(v_reason) not between 3 and 300 then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id into v_company from public.shuttle_vehicle_sessions x where x.id = p_session;                        -- authorize BEFORE any lock
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'session not found' using errcode = 'P0002'; end if;
  if not app_private.shuttle_enabled(v_company) then raise exception 'shuttle operations are not included in the plan' using errcode = '42501'; end if;

  s := app_private.shuttle_lock_session(p_session);                                                                         -- day (share) -> session
  if not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.depart');                                                                    -- AFTER the session lock (see 0090)
  v_res := app_private.shuttle_replay(s.id, 'session.halted', v_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;

  if (select d.status from public.shuttle_operating_days d where d.id = s.day_id) <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if s.state = 'out_of_service' and s.out_of_service_from = 'halted' then
    return jsonb_build_object('outcome', 'already_halted', 'session_id', s.id, 'state', s.state, 'replayed', false); end if;
  if s.state <> 'in_transit' then                                                                                           -- the bus arrived first: an answer, not an error
    return jsonb_build_object('outcome', 'not_in_transit', 'session_id', s.id, 'state', s.state, 'replayed', false); end if;

  select * into v_leg from public.shuttle_legs l where l.session_id = s.id and l.status = 'in_transit' for update;          -- -> leg
  if not found then raise exception 'no leg in transit' using errcode = 'XX000'; end if;
  select count(*) into v_aboard from public.shuttle_boardings d
   where d.run_id = s.current_run_id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);

  update public.shuttle_legs set status = 'interrupted' where id = v_leg.id;
  update public.shuttle_vehicle_sessions set state = 'out_of_service', out_of_service_from = 'halted' where id = s.id;

  v_res := jsonb_build_object('outcome', 'halted', 'session_id', s.id, 'state', 'out_of_service', 'leg_id', v_leg.id, 'run_id', s.current_run_id,
                              'from_pos', v_leg.from_station_idx, 'to_pos', v_leg.to_station_idx, 'aboard', v_aboard, 'replayed', false);
  perform app_private.shuttle_log(v_company, s.day_id, s.id, 'session.halted', jsonb_build_object('result', v_res, 'reason', v_reason), null, v_key);
  perform app_private.write_audit('company_user', v_company, 'shuttle_session.emergency_halt', 'shuttle_session', s.id,
    jsonb_build_object('leg_id', v_leg.id, 'run_id', s.current_run_id, 'vehicle_id', s.vehicle_id, 'driver_id', s.current_driver_id, 'aboard', v_aboard, 'reason', v_reason));
  return v_res;
end $$;

-- ======================= RESUME ON A REPLACEMENT BUS =======================
create function public.shuttle_resume_after_halt(p_session uuid, p_new_bus uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, ''));
  v_company uuid; s public.shuttle_vehicle_sessions%rowtype; v_day public.shuttle_operating_days%rowtype; v_bus public.buses%rowtype; v_leg public.shuttle_legs%rowtype;
  v_res jsonb; v_over jsonb; v_over_bk jsonb; v_aff jsonb; v_new uuid; v_newleg uuid; v_from timestamptz; v_end timestamptz;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or length(v_reason) not between 3 and 300 or p_new_bus is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id into v_company from public.shuttle_vehicle_sessions x where x.id = p_session;                        -- authorize BEFORE any lock
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'session not found' using errcode = 'P0002'; end if;
  if not app_private.shuttle_enabled(v_company) then raise exception 'shuttle operations are not included in the plan' using errcode = '42501'; end if;

  s := app_private.shuttle_lock_session(p_session);                                                                         -- day (share) -> old session
  if not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.depart');
  v_res := app_private.shuttle_replay(s.id, 'session.resumed_after_halt', v_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;

  select * into v_day from public.shuttle_operating_days d where d.id = s.day_id;
  if v_day.status <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if s.state = 'completed' and s.replaced_by_session_id is not null then
    return jsonb_build_object('outcome', 'already_replaced', 'old_session_id', s.id, 'new_session_id', s.replaced_by_session_id, 'replayed', false); end if;
  if s.state <> 'out_of_service' or s.out_of_service_from is distinct from 'halted' then raise exception 'session is not halted' using errcode = '23514'; end if;

  select * into v_bus from public.buses b where b.id = p_new_bus and b.company_id = v_company;
  if not found then raise exception 'bus not found' using errcode = 'P0002'; end if;
  if v_bus.status <> 'active' then raise exception 'bus is not active' using errcode = '23514'; end if;
  if v_bus.id = s.vehicle_id then raise exception 'bus already carries this session' using errcode = '22023'; end if;
  if exists (select 1 from public.shuttle_vehicle_sessions x where x.company_id = v_company and x.vehicle_id = v_bus.id and x.state <> 'completed') then
    raise exception 'bus is already in a live shuttle session' using errcode = '23505'; end if;
  v_from := now();
  v_end := ((v_day.service_date + 1)::timestamp) at time zone v_day.tz;
  if v_from < v_end and exists (select 1 from public.trips t where t.company_id = v_company and t.bus_id = v_bus.id and t.status in ('scheduled', 'boarding', 'in_progress')
                                   and tstzrange(t.departure_at, t.blocked_until) && tstzrange(v_from, v_end)) then
    raise exception 'bus has a scheduled trip in that window' using errcode = '23514'; end if;

  perform 1 from public.shuttle_runs r where r.id = s.current_run_id for update;                                            -- -> run
  perform 1 from public.shuttle_run_segments g where g.run_id = s.current_run_id order by g.seg_idx for update;             -- -> segments

  select jsonb_agg(g.seg_idx order by g.seg_idx) into v_over from public.shuttle_run_segments g
   where g.run_id = s.current_run_id and g.seg_idx >= s.station_idx and g.confirmed_seats > v_bus.capacity;
  if v_over is not null then                                                                                                 -- all or nothing: answer, write nothing
    select jsonb_agg(jsonb_build_object('booking_id', b.id, 'seats', b.seats, 'from_pos', b.from_pos, 'to_pos', b.to_pos, 'status', b.status) order by b.id) into v_over_bk
      from public.shuttle_bookings b
     where b.run_id = s.current_run_id and b.status in ('confirmed', 'boarded')
       and exists (select 1 from jsonb_array_elements_text(v_over) q(x) where q.x::integer >= b.from_pos and q.x::integer < b.to_pos);
    return jsonb_build_object('outcome', 'no_capacity', 'old_session_id', s.id, 'run_id', s.current_run_id, 'new_capacity', v_bus.capacity,
      'overloaded_segments', v_over, 'overloaded_bookings', coalesce(v_over_bk, '[]'::jsonb), 'replayed', false);
  end if;

  select * into v_leg from public.shuttle_legs l
   where l.session_id = s.id and l.status = 'interrupted' and not exists (select 1 from public.shuttle_legs c where c.continuation_of_leg_id = l.id)
   order by l.seq desc limit 1 for update;
  if not found then raise exception 'no interrupted leg to continue' using errcode = 'XX000'; end if;
  select jsonb_agg(b.id order by b.id) into v_aff from public.shuttle_bookings b
   where b.run_id = s.current_run_id and b.status in ('confirmed', 'boarded') and b.to_pos > s.station_idx;

  perform set_config('app.shuttle_swap_run', s.current_run_id::text, true);                                                 -- the carried run is exempt from the aboard guard, this transaction only
  update public.shuttle_vehicle_sessions set state = 'completed', current_run_id = null where id = s.id;
  perform set_config('app.shuttle_swap_run', '', true);
  insert into public.shuttle_vehicle_sessions (company_id, day_id, vehicle_id, state, station_idx, current_driver_id, current_run_id, capacity)
  values (v_company, s.day_id, v_bus.id, 'in_transit', v_leg.from_station_idx, s.current_driver_id, s.current_run_id, v_bus.capacity) returning id into v_new;
  insert into public.shuttle_assignments (company_id, session_id, vehicle_id, driver_id, reason, authorized_by)
  values (v_company, v_new, v_bus.id, s.current_driver_id, v_reason, auth.uid());
  update public.shuttle_runs set session_id = v_new where id = s.current_run_id;
  update public.shuttle_vehicle_sessions set replaced_by_session_id = v_new where id = s.id;
  update public.shuttle_run_segments set capacity = v_bus.capacity where run_id = s.current_run_id and seg_idx >= s.station_idx;
  insert into public.shuttle_legs (company_id, run_id, session_id, seq, from_station_idx, to_station_idx, vehicle_id, driver_id, continuation_of_leg_id, onboard_at_departure)
  values (v_company, v_leg.run_id, v_new, 1, v_leg.from_station_idx, v_leg.to_station_idx, v_bus.id, s.current_driver_id, v_leg.id, v_leg.onboard_at_departure) returning id into v_newleg;

  v_res := jsonb_build_object('outcome', 'replaced', 'old_session_id', s.id, 'new_session_id', v_new, 'run_id', s.current_run_id, 'state', 'in_transit',
    'interrupted_leg_id', v_leg.id, 'leg_id', v_newleg, 'from_pos', v_leg.from_station_idx, 'to_pos', v_leg.to_station_idx,
    'old_vehicle_id', s.vehicle_id, 'new_vehicle_id', v_bus.id, 'driver_id', s.current_driver_id, 'capacity', v_bus.capacity,
    'affected_bookings', coalesce(jsonb_array_length(v_aff), 0), 'replayed', false);
  perform app_private.shuttle_log(v_company, s.day_id, s.id, 'session.resumed_after_halt',
    jsonb_build_object('result', v_res, 'reason', v_reason, 'booking_ids', coalesce(v_aff, '[]'::jsonb)), null, v_key);
  perform app_private.shuttle_log(v_company, s.day_id, v_new, 'session.vehicle_took_over',
    jsonb_build_object('replaces_session_id', s.id, 'old_vehicle_id', s.vehicle_id, 'reason', v_reason, 'emergency', true));
  perform app_private.write_audit('company_user', v_company, 'shuttle_session.resumed_after_halt', 'shuttle_session', s.id,
    jsonb_build_object('old_session_id', s.id, 'new_session_id', v_new, 'old_vehicle_id', s.vehicle_id, 'new_vehicle_id', v_bus.id, 'driver_id', s.current_driver_id,
      'run_id', s.current_run_id, 'interrupted_leg_id', v_leg.id, 'leg_id', v_newleg, 'affected_bookings', coalesce(jsonb_array_length(v_aff), 0), 'reason', v_reason));
  return v_res;
end $$;

revoke all on function public.shuttle_emergency_halt(uuid, text, text) from public, anon;
revoke all on function public.shuttle_resume_after_halt(uuid, uuid, text, text) from public, anon;
grant execute on function public.shuttle_emergency_halt(uuid, text, text) to authenticated;
grant execute on function public.shuttle_resume_after_halt(uuid, uuid, text, text) to authenticated;
