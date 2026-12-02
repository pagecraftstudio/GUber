-- 0090: Continuous Shuttle S7b - replace the BUS of a live session at a station. Builds on 0074-0089.
-- ROLLBACK: drop function public.shuttle_replace_vehicle(uuid, uuid, text, text); re-create (create or replace) from their earlier definitions:
--   app_private.shuttle_session_state_guard() from 0075, app_private.shuttle_session_aboard_guard() from 0083, app_private.shuttle_alight_rows(uuid, uuid[], text) and
--   public.shuttle_alight(uuid, uuid[], text) from 0083, public.shuttle_driver_manifest(uuid) from 0086, public.shuttle_void_boarding(uuid, text, text) from 0084;
--   then drop index shuttle_sessions_replaced_by_uq, constraints shuttle_sessions_replaced_fk / shuttle_sessions_replaced_shape and column replaced_by_session_id.
--   Do the rollback only while no swap happened: after one, the carried run's boardings keep the OLD session id and only the run-based reads find them.
--
-- WHAT A SWAP DOES (plan s13). Permission shuttle.assign (owner, manager, operations). States ready | loading | arrived of an OPEN day. In transit stays blocked (S7c: emergency halt).
--   1. Checks (nothing is locked on the new bus; the unique index on live buses is the arbiter between two swaps onto the same bus): new bus active, not the same bus, free of any live
--      shuttle session, no scheduled trip from now to the end of the day. The driver stays with the session (change him afterwards with shuttle_replace_driver).
--   2. Lock order: day (share) -> old session -> run -> its segments. The new session does not exist yet.
--   3. CAPACITY: every segment from the current station on needs confirmed_seats <= new capacity. Onboard seats are inside those counters. If not: outcome no_capacity with the overloaded
--      segments and the confirmed/boarded bookings on them. NOTHING is written (move or cancel some bookings, then retry).
--   4. Success, one transaction: old session -> completed (frees bus + driver, closes its assignment), NEW session on the new bus with the SAME driver, SAME run, SAME station and the SAME
--      state (ready -> ready, loading -> loading with a fresh visit and loading re-opened, arrived -> arrived with a visit that keeps the real arrival time, so the passengers due here can
--      still alight), new assignment row, the run points at the new session, segment capacity (current station on) rewritten, old.replaced_by_session_id set.
--   5. Tickets, bookings, boardings and counters are NOT touched: tickets are bound to the RUN. Past legs and visits keep the old bus and driver.
-- OUTCOMES: replaced | no_capacity | already_replaced (a second, different key after the swap: points at the new session). Wrong shape stays an error.
--
-- WHY OTHER FUNCTIONS CHANGE: boardings and alightings are history and keep the session that recorded them. Passengers who are aboard at the swap must still show up on the NEW
--   session, so the reads that found them by session now find them by RUN: aboard guard, alight rows, alight, close aboard (through alight rows), driver manifest, void boarding.
--   The completed-session guard still refuses to end a session with passengers aboard; only the run being carried over by this very swap (transaction-local flag app.shuttle_swap_run) is exempt.
-- DEVIATIONS FROM THE PLAN (all intended): the new session mirrors the old state (the plan said loading) so that an arrived bus can still alight; a driver change is a separate call;
--   the signature has an idempotency key (every mutating RPC has one).
-- LOCK NOTE: the rate-limit counter is touched AFTER the session lock (as shuttle_begin does). Before it, the same user swapping in one tab and departing in another deadlocked (40P01) in the race test.
-- SHORTCUTS: no customer notice (S8). affected booking ids are listed in the event in full. The old session keeps current_run_id = null, so it leaves the live overview.
-- EXISTING OBJECTS CHANGED: shuttle_vehicle_sessions gets one nullable column; the six functions above (create or replace, same signatures and grants).
-- RUNNER NOTE: apply before deploying any code that calls shuttle_replace_vehicle.
set search_path = public, extensions;

-- ======================= COLUMN + GUARDS =======================
alter table public.shuttle_vehicle_sessions add column replaced_by_session_id uuid;
alter table public.shuttle_vehicle_sessions
  add constraint shuttle_sessions_replaced_fk foreign key (company_id, replaced_by_session_id) references public.shuttle_vehicle_sessions(company_id, id) on delete restrict,
  add constraint shuttle_sessions_replaced_shape check (replaced_by_session_id is null or (state = 'completed' and replaced_by_session_id <> id));
create unique index shuttle_sessions_replaced_by_uq on public.shuttle_vehicle_sessions (replaced_by_session_id) where replaced_by_session_id is not null;

create or replace function app_private.shuttle_session_state_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.day_id is distinct from old.day_id or new.vehicle_id is distinct from old.vehicle_id then
    raise exception 'shuttle session bus and day cannot change' using errcode = '23514';
  end if;
  if old.replaced_by_session_id is not null and new.replaced_by_session_id is distinct from old.replaced_by_session_id then
    raise exception 'a replaced shuttle session keeps its successor' using errcode = '23514';
  end if;
  if new.state is distinct from old.state and not exists (
       select 1 from (values ('ready','loading'), ('loading','in_transit'), ('in_transit','arrived'), ('arrived','loading'),
                             ('ready','completed'), ('loading','completed'), ('arrived','completed'),
                             ('ready','out_of_service'), ('loading','out_of_service'), ('arrived','out_of_service'), ('in_transit','out_of_service'),
                             ('out_of_service','ready'), ('out_of_service','arrived')) v(a, b)
       where v.a = old.state and v.b = new.state) then
    raise exception 'invalid shuttle session transition % -> %', old.state, new.state using errcode = '23514';
  end if;
  return new;
end $$;

create or replace function app_private.shuttle_session_aboard_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_n bigint;
begin
  if new.state is not distinct from old.state then return new; end if;
  if new.state = 'completed' then
    select count(*) into v_n from public.shuttle_boardings d
     where (d.session_id = old.id or d.run_id in (select r.id from public.shuttle_runs r where r.session_id = old.id))
       and d.run_id::text is distinct from coalesce(current_setting('app.shuttle_swap_run', true), '')
       and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  elsif old.state = 'arrived' and new.state = 'loading' then
    select count(*) into v_n from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id
     where d.run_id = old.current_run_id and b.to_pos = old.station_idx
       and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  else
    return new;
  end if;
  if v_n > 0 then raise exception 'passengers_aboard' using errcode = '23514'; end if;
  return new;
end $$;

-- ======================= RUN-BASED READS (the carried run's passengers follow the run, not the bus) =======================
create or replace function app_private.shuttle_alight_rows(p_session uuid, p_ids uuid[], p_kind text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  s public.shuttle_vehicle_sessions%rowtype; v_visit uuid; v_role text; r record; v_n integer := 0; v_done integer := 0; v_left bigint; v_ids uuid[]; v_bad integer;
begin
  select * into s from public.shuttle_vehicle_sessions x where x.id = p_session;
  select v.id into v_visit from public.shuttle_station_visits v where v.session_id = s.id and v.run_id = s.current_run_id and v.station_idx = s.station_idx;
  if v_visit is null then raise exception 'no visit for the current station' using errcode = 'XX000'; end if;
  v_role := app_private.shuttle_actor_role(s.company_id);

  if p_kind = 'normal' then
    select coalesce(array_agg(d.id order by d.id), '{}') into v_ids from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id
     where d.run_id = s.current_run_id and (p_ids is null or d.id = any (p_ids)) and (p_ids is not null or b.to_pos = s.station_idx)
       and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  else
    select coalesce(array_agg(d.id order by d.id), '{}') into v_ids from public.shuttle_boardings d
     where (d.session_id = s.id or d.run_id = s.current_run_id) and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  end if;

  if p_ids is not null then
    -- every requested id must be a seat still aboard in this session; with 'normal' also due here
    select count(*) into v_bad from unnest(p_ids) q(id) where not (q.id = any (v_ids));
    if v_bad > 0 then raise exception 'invalid_boarding' using errcode = '23514'; end if;
    if p_kind = 'normal' and exists (select 1 from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id where d.id = any (p_ids) and b.to_pos <> s.station_idx) then
      raise exception 'not_due_here' using errcode = '23514'; end if;
    v_ids := (select array_agg(x order by x) from unnest(p_ids) x);
  end if;

  -- bookings are locked in id order (same as every other writer), then each seat is recorded
  perform 1 from public.shuttle_bookings b where b.id in (select d.booking_id from public.shuttle_boardings d where d.id = any (v_ids)) order by b.id for update;
  for r in select d.id as boarding_id, d.ticket_id, d.booking_id from public.shuttle_boardings d where d.id = any (v_ids) order by d.id loop
    insert into public.shuttle_alightings (company_id, boarding_id, ticket_id, booking_id, run_id, session_id, visit_id, pos, kind, alighted_by, alighted_role)
    values (s.company_id, r.boarding_id, r.ticket_id, r.booking_id, (select d.run_id from public.shuttle_boardings d where d.id = r.boarding_id), s.id, v_visit, s.station_idx, p_kind, auth.uid(), v_role);
    v_n := v_n + 1;
  end loop;

  -- a booking with no seat left aboard is finished: status completed, its counters released for the whole booking
  for r in select b.id, b.run_id, b.from_pos, b.to_pos, b.seats from public.shuttle_bookings b
            where b.id in (select d.booking_id from public.shuttle_boardings d where d.id = any (v_ids)) and b.status = 'boarded' order by b.id loop
    select count(*) into v_left from public.shuttle_boardings d where d.booking_id = r.id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
    if v_left = 0 then
      update public.shuttle_bookings set status = 'completed' where id = r.id;
      perform app_private.shuttle_apply_segments(r.run_id, r.from_pos, r.to_pos, r.seats, -1);
      v_done := v_done + 1;
    end if;
  end loop;
  return jsonb_build_object('alighted', v_n, 'completed_bookings', v_done);
end $$;

create or replace function public.shuttle_alight(p_session uuid, p_boarding_ids uuid[], p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_s public.shuttle_vehicle_sessions; v_res jsonb; v_calc jsonb; v_left bigint; v_company uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if p_boarding_ids is not null and (cardinality(p_boarding_ids) not between 1 and 100) then raise exception 'invalid input' using errcode = '22023'; end if;
  -- authorize BEFORE any lock (a stranger must not queue behind someone else's session): operate, or the driver of THIS session. shuttle_begin checks again under the lock.
  select ss.company_id into v_company from public.shuttle_vehicle_sessions ss where ss.id = p_session;
  if v_company is null or not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  v_s := app_private.shuttle_begin(p_session, false, p_key);                                       -- authenticate, key, day -> session, authorize, rate limit
  v_res := app_private.shuttle_replay(v_s.id, 'passengers.alighted', p_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;
  if (select d.status from public.shuttle_operating_days d where d.id = v_s.day_id) <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if v_s.state <> 'arrived' then raise exception 'not_arrived' using errcode = '23514'; end if;
  perform 1 from public.shuttle_runs r where r.id = v_s.current_run_id for update;                 -- -> run
  v_calc := app_private.shuttle_alight_rows(v_s.id, p_boarding_ids, 'normal');
  select count(*) into v_left from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id
   where d.run_id = v_s.current_run_id and b.to_pos = v_s.station_idx and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  v_res := jsonb_build_object('session_id', v_s.id, 'pos', v_s.station_idx, 'outcome', case when (v_calc ->> 'alighted')::integer = 0 then 'nothing_to_alight' else 'alighted' end,
    'alighted', (v_calc ->> 'alighted')::integer, 'completed_bookings', (v_calc ->> 'completed_bookings')::integer, 'still_due', v_left, 'replayed', false);
  perform app_private.shuttle_log(v_s.company_id, v_s.day_id, v_s.id, 'passengers.alighted', jsonb_build_object('result', v_res), null, btrim(p_key));
  return v_res;
end $$;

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
   where d.run_id = s.current_run_id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);

  -- seats that still have to board at THIS station (loading only): a valid ticket of a confirmed or boarded booking that starts here
  select coalesce(jsonb_agg(jsonb_build_object('booking_id', b.id, 'name', coalesce(c.full_name, 'Walk-in'), 'seats', b.seats,
           'boarded_seats', (select count(*) from public.shuttle_boardings d where d.booking_id = b.id), 'to_pos', b.to_pos,
           'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, b.to_pos)) order by b.to_pos, b.id), '[]'::jsonb) into v_here
    from public.shuttle_bookings b left join public.customers c on c.id = b.customer_id
   where s.state = 'loading' and b.run_id = s.current_run_id and b.from_pos = s.station_idx and b.status in ('confirmed', 'boarded')
     and exists (select 1 from public.shuttle_tickets t where t.booking_id = b.id and t.status = 'valid');

  select coalesce(jsonb_agg(jsonb_build_object('pos', q.to_pos, 'name', app_private.shuttle_station_name(v_day.stations, v_run.direction, q.to_pos), 'seats', q.n) order by q.to_pos), '[]'::jsonb) into v_next
    from (select b.to_pos, count(*) as n from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id
           where d.run_id = s.current_run_id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id) group by b.to_pos) q;

  select coalesce(jsonb_agg(jsonb_build_object('from_pos', g.seg_idx, 'to_pos', g.seg_idx + 1, 'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, g.seg_idx + 1), 'free', greatest(g.capacity - g.confirmed_seats, 0)) order by g.seg_idx), '[]'::jsonb) into v_free
    from public.shuttle_run_segments g where g.run_id = s.current_run_id and g.seg_idx >= s.station_idx;

  return jsonb_build_object('session', jsonb_build_object('id', s.id, 'state', s.state, 'pos', s.station_idx, 'capacity', s.capacity, 'run_id', s.current_run_id, 'direction', v_run.direction,
      'station_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, s.station_idx), 'is_last_station', s.station_idx >= v_n - 1),
    'aboard', v_aboard, 'aboard_count', jsonb_array_length(v_aboard), 'boarding_here', v_here, 'alighting_by_station', v_next, 'free_ahead', v_free);
end $$;

create or replace function public.shuttle_void_boarding(p_boarding uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_reason text := btrim(coalesce(p_reason, '')); v_session uuid; v_company uuid; v_s public.shuttle_vehicle_sessions; v_res jsonb;
  bd public.shuttle_boardings%rowtype; b public.shuttle_bookings%rowtype; v_left bigint; v_other_alight bigint; v_end text := null; v_voided_tickets integer := 0;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_reason) not between 3 and 300 or p_boarding is null then raise exception 'invalid input' using errcode = '22023'; end if;
  -- authorize BEFORE any lock (operate only)
  select r.session_id, d.company_id into v_session, v_company from public.shuttle_boardings d join public.shuttle_runs r on r.id = d.run_id where d.id = p_boarding;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.operate') then raise exception 'boarding not found' using errcode = 'P0002'; end if;
  v_s := app_private.shuttle_begin(v_session, true, p_key);                                      -- day (share) -> session; authorizes again under the lock; rate limit
  v_res := app_private.shuttle_replay(v_s.id, 'boarding.voided', p_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;
  if (select d.status from public.shuttle_operating_days d where d.id = v_s.day_id) <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  select * into bd from public.shuttle_boardings d where d.id = p_boarding;
  perform 1 from public.shuttle_runs r where r.id = bd.run_id for update;                         -- -> run
  select * into b from public.shuttle_bookings x where x.id = bd.booking_id for update;           -- -> booking
  if exists (select 1 from public.shuttle_alightings a where a.boarding_id = bd.id) then raise exception 'not_aboard' using errcode = '23514'; end if;

  insert into public.shuttle_alightings (company_id, boarding_id, ticket_id, booking_id, run_id, session_id, visit_id, pos, kind, alighted_by, alighted_role)
  values (bd.company_id, bd.id, bd.ticket_id, bd.booking_id, bd.run_id, bd.session_id, bd.visit_id, bd.pos, 'void', auth.uid(), app_private.shuttle_actor_role(bd.company_id));
  update public.shuttle_tickets set status = 'void', voided_at = now() where id = bd.ticket_id and status = 'boarded';

  select count(*) into v_left from public.shuttle_boardings d where d.booking_id = b.id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  if v_left = 0 and b.status = 'boarded' then
    select count(*) into v_other_alight from public.shuttle_alightings a where a.booking_id = b.id and a.kind <> 'void';
    if v_other_alight = 0 then
      update public.shuttle_tickets set status = 'void', voided_at = now() where booking_id = b.id and status = 'valid';
      get diagnostics v_voided_tickets = row_count;
      update public.shuttle_bookings set status = 'no_show' where id = b.id;
      v_end := 'no_show';
    else
      update public.shuttle_bookings set status = 'completed' where id = b.id;
      v_end := 'completed';
    end if;
    perform app_private.shuttle_apply_segments(b.run_id, b.from_pos, b.to_pos, b.seats, -1);
  end if;

  v_res := jsonb_build_object('session_id', v_s.id, 'boarding_id', bd.id, 'booking_id', b.id, 'outcome', 'voided', 'booking_ended_as', v_end,
    'voided_unscanned_tickets', v_voided_tickets, 'replayed', false);
  perform app_private.shuttle_log(v_s.company_id, v_s.day_id, v_s.id, 'boarding.voided', jsonb_build_object('result', v_res, 'reason', v_reason), null, btrim(p_key));
  perform app_private.write_audit('company_user', v_s.company_id, 'shuttle_boarding.void', 'shuttle_boarding', bd.id,
    jsonb_build_object('reason', v_reason, 'booking_id', b.id, 'booking_ended_as', v_end));
  return v_res;
end $$;

-- ======================= VEHICLE SWAP =======================
create function public.shuttle_replace_vehicle(p_session uuid, p_new_bus uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, ''));
  v_company uuid; s public.shuttle_vehicle_sessions%rowtype; v_day public.shuttle_operating_days%rowtype; v_bus public.buses%rowtype; v_visit public.shuttle_station_visits%rowtype;
  v_res jsonb; v_over jsonb; v_over_bk jsonb; v_aff jsonb; v_new uuid; v_from timestamptz; v_end timestamptz;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or length(v_reason) not between 3 and 300 or p_new_bus is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id into v_company from public.shuttle_vehicle_sessions x where x.id = p_session;                         -- authorize BEFORE any lock
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.assign') then raise exception 'session not found' using errcode = 'P0002'; end if;
  if not app_private.shuttle_enabled(v_company) then raise exception 'shuttle operations are not included in the plan' using errcode = '42501'; end if;

  s := app_private.shuttle_lock_session(p_session);                                                                          -- day (share) -> old session
  if not app_private.has_permission(v_company, 'shuttle.assign') then raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.depart');                                                                     -- AFTER the session lock, like shuttle_begin (the counter row must never be held while waiting for a session)
  v_res := app_private.shuttle_replay(s.id, 'session.vehicle_replaced', v_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;

  select * into v_day from public.shuttle_operating_days d where d.id = s.day_id;
  if v_day.status <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if s.state = 'completed' then
    if s.replaced_by_session_id is not null then
      return jsonb_build_object('outcome', 'already_replaced', 'old_session_id', s.id, 'new_session_id', s.replaced_by_session_id, 'replayed', false); end if;
    raise exception 'session is completed' using errcode = '23514'; end if;
  if s.state not in ('ready', 'loading', 'arrived') then raise exception 'action not allowed in state %', s.state using errcode = '23514'; end if;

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

  select * into v_visit from public.shuttle_station_visits v where v.session_id = s.id and v.run_id = s.current_run_id and v.station_idx = s.station_idx;
  if s.state <> 'ready' and not found then raise exception 'no visit for the current station' using errcode = 'XX000'; end if;
  select jsonb_agg(b.id order by b.id) into v_aff from public.shuttle_bookings b
   where b.run_id = s.current_run_id and b.status in ('confirmed', 'boarded') and b.to_pos > s.station_idx;

  -- old session out (its run is exempt from the passengers-aboard guard, only inside this transaction), new session in, same driver
  perform set_config('app.shuttle_swap_run', s.current_run_id::text, true);
  update public.shuttle_vehicle_sessions set state = 'completed', current_run_id = null where id = s.id;
  perform set_config('app.shuttle_swap_run', '', true);
  insert into public.shuttle_vehicle_sessions (company_id, day_id, vehicle_id, state, station_idx, current_driver_id, current_run_id, capacity)
  values (v_company, s.day_id, v_bus.id, s.state, s.station_idx, s.current_driver_id, s.current_run_id, v_bus.capacity) returning id into v_new;
  insert into public.shuttle_assignments (company_id, session_id, vehicle_id, driver_id, reason, authorized_by)
  values (v_company, v_new, v_bus.id, s.current_driver_id, v_reason, auth.uid());
  update public.shuttle_runs set session_id = v_new where id = s.current_run_id;
  update public.shuttle_vehicle_sessions set replaced_by_session_id = v_new where id = s.id;
  update public.shuttle_run_segments set capacity = v_bus.capacity where run_id = s.current_run_id and seg_idx >= s.station_idx;
  if s.state <> 'ready' then
    insert into public.shuttle_station_visits (company_id, session_id, run_id, station_idx, arrived_at, loading_started_at, arrival_recorded_by, late_recorded)
    values (v_company, v_new, s.current_run_id, s.station_idx, v_visit.arrived_at, case when s.state = 'loading' then now() end, auth.uid(), v_visit.late_recorded);
  end if;

  v_res := jsonb_build_object('outcome', 'replaced', 'old_session_id', s.id, 'new_session_id', v_new, 'run_id', s.current_run_id, 'state', s.state, 'station_pos', s.station_idx,
    'old_vehicle_id', s.vehicle_id, 'new_vehicle_id', v_bus.id, 'driver_id', s.current_driver_id, 'capacity', v_bus.capacity,
    'affected_bookings', coalesce(jsonb_array_length(v_aff), 0), 'replayed', false);
  perform app_private.shuttle_log(v_company, s.day_id, s.id, 'session.vehicle_replaced',
    jsonb_build_object('result', v_res, 'reason', v_reason, 'booking_ids', coalesce(v_aff, '[]'::jsonb)), null, v_key);
  perform app_private.shuttle_log(v_company, s.day_id, v_new, 'session.vehicle_took_over', jsonb_build_object('replaces_session_id', s.id, 'old_vehicle_id', s.vehicle_id, 'reason', v_reason));
  perform app_private.write_audit('company_user', v_company, 'shuttle_session.vehicle_replaced', 'shuttle_session', s.id,
    jsonb_build_object('old_session_id', s.id, 'new_session_id', v_new, 'old_vehicle_id', s.vehicle_id, 'new_vehicle_id', v_bus.id, 'driver_id', s.current_driver_id,
      'run_id', s.current_run_id, 'station_pos', s.station_idx, 'state', s.state, 'affected_bookings', coalesce(jsonb_array_length(v_aff), 0), 'reason', v_reason));
  return v_res;
end $$;

revoke all on function public.shuttle_replace_vehicle(uuid, uuid, text, text) from public, anon;
grant execute on function public.shuttle_replace_vehicle(uuid, uuid, text, text) to authenticated;
