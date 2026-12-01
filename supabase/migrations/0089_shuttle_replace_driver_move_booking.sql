-- 0089: Continuous Shuttle S7a - replace the driver of a live session, move a confirmed booking to another run. Builds on 0074-0088.
-- ROLLBACK: restore app_private.shuttle_booking_guard() and app_private.shuttle_ticket_guard() from 0084 / 0079 (create or replace); drop functions
--   public.shuttle_replace_driver(uuid, uuid, text, text), public.shuttle_move_booking(uuid, uuid, text, text). Past events/audit rows stay as history.
--
-- DRIVER SWAP (plan s13): permission shuttle.assign (owner, manager, operations). Any live session of an OPEN day. The new driver must be active, free of any other live session and of
--   scheduled trips from now to the end of the day (same check as shuttle_start_day). The open assignment row is closed (effective_to = now) and a new one inserted; sessions.current_driver_id
--   follows, so the new driver's RLS-free reads (is_my_shuttle_driver) switch at once and the old driver loses access. Bookings, tickets and past legs are untouched (legs keep their driver snapshot).
-- MOVE BOOKING: permission shuttle.confirm (owner, manager, booking staff). Only a CONFIRMED booking (boarded ones are on a bus), to ANOTHER run of the SAME day and SAME direction (so the
--   stations mean the same), still planned/active, not yet past the booking's boarding station, with room on every segment. One transaction: release on the old run, hold on the new run,
--   booking and its tickets get the new run_id. Tickets keep their token and status (they stay valid). The booking guard allows a run change only inside this function (transaction-local flag).
--   Lock order: day (share) -> sessions (id order) -> runs (id order) -> booking. Authorization comes before every lock.
-- Answers are OUTCOMES: moved | already_there | not_confirmed | run_closed | too_late | no_capacity (+ the full segments). Wrong shape (other day / other direction) stays an error.
-- SHORTCUTS: the old run is not checked for "already left" (moving a stranded booking to the next bus is useful). Only one booking per call. No customer notice (S8).

create or replace function app_private.shuttle_booking_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if not exists (select 1 from public.shuttle_runs r where r.id = new.run_id and r.company_id = new.company_id and r.day_id = new.day_id) then
      raise exception 'booking run does not belong to the day' using errcode = '23514'; end if;
    if (select count(*) from public.shuttle_run_segments g where g.run_id = new.run_id and g.seg_idx >= new.from_pos and g.seg_idx < new.to_pos) <> new.to_pos - new.from_pos then
      raise exception 'booking stations are outside the run' using errcode = '23514'; end if;
    return new;
  end if;
  if new.day_id is distinct from old.day_id or new.customer_id is distinct from old.customer_id
     or (new.run_id is distinct from old.run_id and not (old.status = 'confirmed' and new.status = 'confirmed' and coalesce(current_setting('app.shuttle_move', true), '') = 'on'))
     or new.from_pos is distinct from old.from_pos or new.to_pos is distinct from old.to_pos or new.seats is distinct from old.seats
     or new.source is distinct from old.source or new.request_key is distinct from old.request_key or new.requested_at is distinct from old.requested_at then
    raise exception 'a shuttle booking cannot change its run, stations, seats or owner' using errcode = '23514'; end if;
  if new.status is distinct from old.status and not exists (
       select 1 from (values ('requested','confirmed'), ('requested','rejected'), ('requested','cancelled'), ('requested','expired'),
                             ('confirmed','cancelled'), ('confirmed','no_show'), ('confirmed','boarded'), ('boarded','completed'), ('boarded','no_show')) v(a, b)
       where v.a = old.status and v.b = new.status) then
    raise exception 'invalid shuttle booking transition % -> %', old.status, new.status using errcode = '23514'; end if;
  return new;
end $$;

create or replace function app_private.shuttle_ticket_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.id is distinct from old.id or new.company_id is distinct from old.company_id or new.booking_id is distinct from old.booking_id
     or (new.run_id is distinct from old.run_id and not (old.status = 'valid' and new.status = 'valid' and coalesce(current_setting('app.shuttle_move', true), '') = 'on'))
     or new.ticket_index is distinct from old.ticket_index or new.created_at is distinct from old.created_at then
    raise exception 'a shuttle ticket cannot change its booking, run or seat number' using errcode = '23514';
  end if;
  if old.status <> 'valid' and (new.token_hash is distinct from old.token_hash or new.token_issued_at is distinct from old.token_issued_at) then
    raise exception 'a used or void shuttle ticket keeps its token' using errcode = '23514';
  end if;
  if new.status is distinct from old.status and not exists (
       select 1 from (values ('valid', 'boarded'), ('valid', 'void'), ('boarded', 'void')) v(a, b) where v.a = old.status and v.b = new.status) then
    raise exception 'invalid shuttle ticket transition % -> %', old.status, new.status using errcode = '23514';
  end if;
  return new;
end $$;

-- ======================= DRIVER SWAP =======================
create function public.shuttle_replace_driver(p_session uuid, p_new_driver uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, ''));
  v_company uuid; v_s public.shuttle_vehicle_sessions%rowtype; v_day public.shuttle_operating_days%rowtype; v_drv public.drivers%rowtype;
  v_res jsonb; v_from timestamptz; v_end timestamptz; v_old uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or length(v_reason) not between 3 and 300 or p_new_driver is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select s.company_id into v_company from public.shuttle_vehicle_sessions s where s.id = p_session;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.assign') then raise exception 'session not found' using errcode = 'P0002'; end if;
  if not app_private.shuttle_enabled(v_company) then raise exception 'shuttle operations are not included in the plan' using errcode = '42501'; end if;
  perform app_private.rate_limit_hit('shuttle.depart');

  v_s := app_private.shuttle_lock_session(p_session);
  if not app_private.has_permission(v_company, 'shuttle.assign') then raise exception 'session not found' using errcode = 'P0002'; end if;
  v_res := app_private.shuttle_replay(v_s.id, 'session.driver_replaced', v_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;

  select * into v_day from public.shuttle_operating_days d where d.id = v_s.day_id;
  if v_day.status <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if v_s.state = 'completed' then raise exception 'session is completed' using errcode = '23514'; end if;
  select * into v_drv from public.drivers d where d.id = p_new_driver and d.company_id = v_company;
  if not found then raise exception 'driver not found' using errcode = 'P0002'; end if;
  if v_drv.status <> 'active' then raise exception 'driver is not active' using errcode = '23514'; end if;
  if v_drv.id = v_s.current_driver_id then raise exception 'driver already drives this session' using errcode = '22023'; end if;
  if exists (select 1 from public.shuttle_vehicle_sessions s where s.company_id = v_company and s.current_driver_id = v_drv.id and s.state <> 'completed') then
    raise exception 'driver is already in a live shuttle session' using errcode = '23505'; end if;
  v_from := now();
  v_end := ((v_day.service_date + 1)::timestamp) at time zone v_day.tz;
  if v_from < v_end and exists (select 1 from public.trips t where t.company_id = v_company and t.driver_id = v_drv.id and t.status in ('scheduled', 'boarding', 'in_progress')
                                   and tstzrange(t.departure_at, t.blocked_until) && tstzrange(v_from, v_end)) then
    raise exception 'driver has a scheduled trip in that window' using errcode = '23514'; end if;

  v_old := v_s.current_driver_id;
  update public.shuttle_assignments set effective_to = now() where session_id = v_s.id and effective_to is null;
  insert into public.shuttle_assignments (company_id, session_id, vehicle_id, driver_id, reason, authorized_by)
  values (v_company, v_s.id, v_s.vehicle_id, v_drv.id, v_reason, auth.uid());
  update public.shuttle_vehicle_sessions set current_driver_id = v_drv.id where id = v_s.id;

  v_res := jsonb_build_object('session_id', v_s.id, 'old_driver_id', v_old, 'new_driver_id', v_drv.id, 'replayed', false);
  perform app_private.shuttle_log(v_company, v_s.day_id, v_s.id, 'session.driver_replaced', jsonb_build_object('result', v_res, 'reason', v_reason, 'state', v_s.state), null, v_key);
  perform app_private.write_audit('company_user', v_company, 'shuttle_session.driver_replaced', 'shuttle_session', v_s.id,
    jsonb_build_object('old_driver_id', v_old, 'new_driver_id', v_drv.id, 'reason', v_reason, 'state', v_s.state));
  return v_res;
end $$;

-- ======================= MOVE A BOOKING =======================
create function public.shuttle_move_booking(p_booking uuid, p_to_run uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, ''));
  v_company uuid; v_day uuid; v_from_run uuid; v_from_sess uuid; v_to_sess uuid; v_dir_to text;
  b public.shuttle_bookings%rowtype; rf public.shuttle_runs%rowtype; rt public.shuttle_runs%rowtype;
  v_outcome text; v_res jsonb; v_over jsonb; v_kind text; v_prev jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or length(v_reason) not between 3 and 300 or p_to_run is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select bk.company_id, bk.day_id, bk.run_id into v_company, v_day, v_from_run from public.shuttle_bookings bk where bk.id = p_booking;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.confirm') then raise exception 'booking not found' using errcode = 'P0002'; end if;
  select r.session_id into v_to_sess from public.shuttle_runs r where r.id = p_to_run and r.company_id = v_company;
  if v_to_sess is null then raise exception 'run not found' using errcode = 'P0002'; end if;
  select r.session_id into v_from_sess from public.shuttle_runs r where r.id = v_from_run;
  perform app_private.rate_limit_hit('shuttle.decide');

  perform 1 from public.shuttle_operating_days d where d.id = v_day for share;
  perform 1 from public.shuttle_vehicle_sessions s where s.id in (v_from_sess, v_to_sess) order by s.id for update;
  perform 1 from public.shuttle_runs r where r.id in (v_from_run, p_to_run) order by r.id for update;
  select * into b from public.shuttle_bookings bk where bk.id = p_booking for update;
  if not app_private.has_permission(v_company, 'shuttle.confirm') then raise exception 'booking not found' using errcode = 'P0002'; end if;

  select e.kind, e.payload -> 'result' into v_kind, v_prev from public.shuttle_events e where e.session_id = v_to_sess and e.idempotency_key = v_key;
  if v_kind is not null then
    if v_kind <> 'booking.moved' then raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    return v_prev || jsonb_build_object('replayed', true);
  end if;

  select * into rf from public.shuttle_runs r where r.id = b.run_id;
  select * into rt from public.shuttle_runs r where r.id = p_to_run;
  if rt.day_id <> b.day_id then raise exception 'run is on another day' using errcode = '22023'; end if;
  if rt.direction <> rf.direction then raise exception 'run goes the other way' using errcode = '22023'; end if;
  if (select d.status from public.shuttle_operating_days d where d.id = b.day_id) <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;

  if b.run_id = p_to_run then v_outcome := 'already_there';
  elsif b.status <> 'confirmed' then v_outcome := 'not_confirmed';
  elsif rt.status not in ('planned', 'active') then v_outcome := 'run_closed';
  elsif exists (select 1 from public.shuttle_legs l where l.run_id = rt.id and l.from_station_idx >= b.from_pos and l.status <> 'interrupted') then v_outcome := 'too_late';
  else
    select jsonb_agg(g.seg_idx order by g.seg_idx) into v_over from public.shuttle_run_segments g
     where g.run_id = rt.id and g.seg_idx >= b.from_pos and g.seg_idx < b.to_pos and g.confirmed_seats + b.seats > g.capacity;
    v_outcome := case when v_over is null then 'moved' else 'no_capacity' end;
  end if;

  if v_outcome = 'moved' then
    perform app_private.shuttle_apply_segments(b.run_id, b.from_pos, b.to_pos, b.seats, -1);
    perform app_private.shuttle_apply_segments(rt.id, b.from_pos, b.to_pos, b.seats, 1);
    perform set_config('app.shuttle_move', 'on', true);
    update public.shuttle_bookings set run_id = rt.id where id = b.id;
    update public.shuttle_tickets set run_id = rt.id where booking_id = b.id;
    perform set_config('app.shuttle_move', 'off', true);
  end if;

  v_res := jsonb_build_object('outcome', v_outcome, 'booking_id', b.id, 'from_run_id', b.run_id, 'to_run_id', rt.id,
                              'overloaded_segments', coalesce(v_over, '[]'::jsonb), 'replayed', false);
  if v_outcome = 'moved' then
    perform app_private.shuttle_log(v_company, b.day_id, v_to_sess, 'booking.moved',
      jsonb_build_object('result', v_res, 'reason', v_reason, 'seats', b.seats, 'from_pos', b.from_pos, 'to_pos', b.to_pos), null, v_key);
    perform app_private.write_audit('company_user', v_company, 'shuttle_booking.moved', 'shuttle_booking', b.id,
      jsonb_build_object('from_run_id', b.run_id, 'to_run_id', rt.id, 'seats', b.seats, 'reason', v_reason));
  end if;
  return v_res;
end $$;

revoke all on function public.shuttle_replace_driver(uuid, uuid, text, text) from public, anon;
revoke all on function public.shuttle_move_booking(uuid, uuid, text, text) from public, anon;
grant execute on function public.shuttle_replace_driver(uuid, uuid, text, text) to authenticated;
grant execute on function public.shuttle_move_booking(uuid, uuid, text, text) to authenticated;
