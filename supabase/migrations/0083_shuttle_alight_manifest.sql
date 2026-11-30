-- 0083: Continuous Shuttle, phase S5b - alight + manifest. Builds on 0074-0082. trips, scheduled tickets and boarding_events are NOT touched.
--
-- WHAT THIS ADDS
--   Table   shuttle_alightings        append-only, one row per boarded SEAT that got off. unique(boarding_id). kind normal | manual_close | auto_close (auto_close: no producer yet).
--   RPCs    shuttle_alight(session, boarding_ids|null, key)   state ARRIVED. Alights seats that are DUE at this station (booking.to_pos = station). null = everyone due.
--           shuttle_close_aboard(session, reason, key)        MANAGER (shuttle.operate) only. Alights every seat still aboard as manual_close. Reason 3..300 chars, audited.
--           shuttle_driver_manifest(session)                  read: who is aboard, who is due here, who boards here, free seats ahead. Name, seats, from/to. NEVER a phone.
--   Guard   trigger on shuttle_vehicle_sessions.state: leaving ARRIVED for loading (or reversing) while a seat that is due at that station is still aboard, or becoming
--           COMPLETED while ANY seat is aboard, raises 23514 'passengers_aboard'. Placed on the table so open_loading, end_session and every future path obey it.
--   Changed public.shuttle_depart (0082: onboard_at_departure ignores seats already alighted) and app_private.shuttle_ticket_drift (0079/0082: a completed booking
--           is checked like a boarded one). Nothing else.
--
-- RULES
--   * A booking whose boarded seats have ALL alighted becomes status 'completed' (the status already in the 0077 CHECK, guard and TS types; it IS "alighted"). Its segment
--     counters are released then, for the whole booking (S5-D1: a seat of a boarded booking that stayed behind kept its counter until now).
--   * Partial alight (some seats of a party): the booking stays boarded and keeps its counters.
--   * Only a seat DUE at the station can alight by shuttle_alight (refusal 'not_due_here'). Anything else goes through the manager's shuttle_close_aboard.
--   * Refusals are 23514 with a stable message: not_arrived, not_due_here, invalid_boarding, passengers_aboard.
--   * Lock order unchanged: day (share) -> session -> run -> booking (id order) -> nothing after.
--   * Idempotent: same key -> stored result (replayed:true). Another key on already alighted seats -> nothing_to_alight answer (not an error) for the "all due" call.
--
-- NOT HERE: void boarding (S5c), MASAR scan (S5c), payment due / cash collection (S6), driver screens (S5e), the manager manifest page (S5f).
-- ROLLBACK (only while no alighting matters): drop trigger shuttle_session_aboard_guard on public.shuttle_vehicle_sessions; drop function app_private.shuttle_session_aboard_guard();
--   drop function public.shuttle_driver_manifest(uuid), public.shuttle_close_aboard(uuid, text, text), public.shuttle_alight(uuid, uuid[], text), app_private.shuttle_alight_rows(uuid, uuid[], text);
--   drop table public.shuttle_alightings; then re-create shuttle_depart from 0082 and shuttle_ticket_drift from 0082.
-- RUNNER NOTE: apply before deploying the driver screens (S5e).
set search_path = public, extensions;

-- ======================= TABLE =======================
create table public.shuttle_alightings (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  boarding_id uuid not null,
  ticket_id uuid not null,
  booking_id uuid not null,
  run_id uuid not null,
  session_id uuid not null,
  visit_id uuid not null,
  pos smallint not null check (pos >= 0),
  kind text not null default 'normal' check (kind in ('normal', 'manual_close', 'auto_close')),
  alighted_by uuid references public.profiles(id) on delete set null,
  alighted_role text check (alighted_role is null or length(alighted_role) between 1 and 40),
  alighted_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (company_id, id),
  constraint shuttle_alightings_boarding_uq unique (boarding_id),
  constraint shuttle_alightings_boarding_fk foreign key (company_id, boarding_id) references public.shuttle_boardings(company_id, id) on delete restrict,
  constraint shuttle_alightings_booking_fk foreign key (company_id, booking_id) references public.shuttle_bookings(company_id, id) on delete restrict,
  constraint shuttle_alightings_run_fk foreign key (company_id, run_id) references public.shuttle_runs(company_id, id) on delete restrict,
  constraint shuttle_alightings_session_fk foreign key (company_id, session_id) references public.shuttle_vehicle_sessions(company_id, id) on delete restrict,
  constraint shuttle_alightings_visit_fk foreign key (company_id, visit_id) references public.shuttle_station_visits(company_id, id) on delete restrict
);
create index shuttle_alightings_booking_idx on public.shuttle_alightings (company_id, booking_id);
create index shuttle_alightings_session_idx on public.shuttle_alightings (company_id, session_id, alighted_at);

create trigger "000_tenant_guard" before insert or update on public.shuttle_alightings for each row execute function app_private.tenant_guard();
create trigger forbid_company_id_change before update on public.shuttle_alightings for each row execute function app_private.forbid_company_id_change();
create trigger forbid_modify_row before update or delete on public.shuttle_alightings for each row execute function app_private.forbid_modify();
create trigger forbid_modify_stmt before truncate on public.shuttle_alightings for each statement execute function app_private.forbid_modify();
alter table public.shuttle_alightings enable row level security;
revoke all on public.shuttle_alightings from public, anon, authenticated;
grant select on public.shuttle_alightings to authenticated;
create policy tenant_select on public.shuttle_alightings for select to authenticated using (app_private.has_permission(company_id, 'shuttle.read'));
create policy platform_select on public.shuttle_alightings for select to authenticated using (app_private.is_platform_user());

-- ======================= DRIFT: completed is checked like boarded =======================
create or replace function app_private.shuttle_ticket_drift() returns table (booking_id uuid, status text, seats smallint, live_tickets bigint)
language sql stable security definer set search_path = '' as $$
  select b.id, b.status, b.seats, count(t.id) filter (where t.status <> 'void')
  from public.shuttle_bookings b left join public.shuttle_tickets t on t.booking_id = b.id
  group by b.id, b.status, b.seats
  having case
    when b.status in ('boarded', 'completed') then not (
           count(t.id) filter (where t.status <> 'void') between count(t.id) filter (where t.status = 'boarded') and b.seats
       and count(t.id) filter (where t.status = 'boarded') = (select count(*) from public.shuttle_boardings d where d.booking_id = b.id))
    when b.status = 'confirmed' then count(t.id) filter (where t.status <> 'void') <> b.seats
    else count(t.id) filter (where t.status <> 'void') <> 0 end
$$;

-- ======================= GUARD: nobody is left aboard behind a state change =======================
create function app_private.shuttle_session_aboard_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_n bigint;
begin
  if new.state is not distinct from old.state then return new; end if;
  if new.state = 'completed' then
    select count(*) into v_n from public.shuttle_boardings d
     where d.session_id = old.id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  elsif old.state = 'arrived' and new.state = 'loading' then
    select count(*) into v_n from public.shuttle_boardings d join public.shuttle_bookings b on b.id = d.booking_id
     where d.session_id = old.id and d.run_id = old.current_run_id and b.to_pos = old.station_idx
       and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  else
    return new;
  end if;
  if v_n > 0 then raise exception 'passengers_aboard' using errcode = '23514'; end if;
  return new;
end $$;
revoke all on function app_private.shuttle_session_aboard_guard() from public, anon, authenticated;
create trigger shuttle_session_aboard_guard before update of state on public.shuttle_vehicle_sessions for each row execute function app_private.shuttle_session_aboard_guard();

-- ======================= DEPART (0082 + alighted seats are not aboard) =======================
create or replace function public.shuttle_depart(p_session uuid, p_expected_state text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_s public.shuttle_vehicle_sessions; v_run public.shuttle_runs; v_day public.shuttle_operating_days; v_visit public.shuttle_station_visits;
  v_res jsonb; v_n integer; v_seq integer; v_leg uuid; v_sweep jsonb; v_onboard integer;
begin
  v_s := app_private.shuttle_begin(p_session, false, p_key);
  v_res := app_private.shuttle_replay(v_s.id, 'leg.departed', p_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;
  perform app_private.shuttle_assert(v_s, p_expected_state, array['loading']);
  select * into v_run from public.shuttle_runs r where r.id = v_s.current_run_id for update;
  select * into v_day from public.shuttle_operating_days d where d.id = v_s.day_id;
  v_n := jsonb_array_length(v_day.stations);
  if v_s.station_idx >= v_n - 1 then raise exception 'nothing ahead of the last station' using errcode = '23514'; end if;
  select * into v_visit from public.shuttle_station_visits v where v.session_id = v_s.id and v.run_id = v_run.id and v.station_idx = v_s.station_idx for update;
  if not found then raise exception 'no visit for the current station' using errcode = 'XX000'; end if;

  -- S4b/S5a: the bus leaves this station. Requests and unboarded confirmed bookings that board here (or earlier) are settled NOW, under the run lock.
  v_sweep := app_private.shuttle_sweep_at_departure(v_run.id, v_s.company_id, v_s.day_id, v_s.id, v_s.station_idx);
  -- S5a: a REAL head count = the seats actually scanned aboard whose trip continues past this station (not the seats of a boarded booking: one of two may have stayed behind)
  select count(*) into v_onboard from public.shuttle_boardings bd join public.shuttle_bookings b on b.id = bd.booking_id
   where bd.run_id = v_run.id and bd.company_id = v_s.company_id and b.from_pos <= v_s.station_idx and b.to_pos > v_s.station_idx
     and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = bd.id);
  update public.shuttle_station_visits set loading_closed_at = coalesce(loading_closed_at, now()), departed_at = now() where id = v_visit.id;
  select coalesce(max(l.seq), 0) + 1 into v_seq from public.shuttle_legs l where l.session_id = v_s.id;
  insert into public.shuttle_legs (company_id, run_id, session_id, seq, from_station_idx, to_station_idx, vehicle_id, driver_id, onboard_at_departure)
  values (v_s.company_id, v_run.id, v_s.id, v_seq, v_s.station_idx, v_s.station_idx + 1, v_s.vehicle_id, v_s.current_driver_id, v_onboard) returning id into v_leg;
  update public.shuttle_runs set status = 'active' where id = v_run.id and status = 'planned';
  update public.shuttle_vehicle_sessions set state = 'in_transit' where id = v_s.id;

  v_res := jsonb_build_object('session_id', v_s.id, 'state', 'in_transit', 'leg_id', v_leg, 'seq', v_seq, 'run_id', v_run.id,
    'from_pos', v_s.station_idx, 'to_pos', v_s.station_idx + 1,
    'from_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, v_s.station_idx),
    'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, v_s.station_idx + 1),
    'expired_requests', (v_sweep ->> 'expired')::integer, 'no_shows', (v_sweep ->> 'no_show')::integer, 'voided_tickets', (v_sweep ->> 'voided_tickets')::integer, 'onboard', v_onboard, 'replayed', false);
  perform app_private.shuttle_log(v_s.company_id, v_s.day_id, v_s.id, 'leg.departed', jsonb_build_object('result', v_res), null, btrim(p_key));
  return v_res;
end $$;


-- ======================= ALIGHT ROWS (shared; caller holds day -> session -> run) =======================
-- p_ids null = every seat of this session's current run that is aboard AND due at the current station. Otherwise exactly those ids (each must be aboard in this run).
-- kind 'normal' demands every id be due here; 'manual_close' takes anything aboard. Returns {alighted, completed_bookings}.
create function app_private.shuttle_alight_rows(p_session uuid, p_ids uuid[], p_kind text) returns jsonb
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
     where d.session_id = s.id and d.run_id = s.current_run_id and (p_ids is null or d.id = any (p_ids)) and (p_ids is not null or b.to_pos = s.station_idx)
       and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  else
    select coalesce(array_agg(d.id order by d.id), '{}') into v_ids from public.shuttle_boardings d
     where d.session_id = s.id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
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
revoke all on function app_private.shuttle_alight_rows(uuid, uuid[], text) from public, anon, authenticated;

-- ======================= ALIGHT =======================
create function public.shuttle_alight(p_session uuid, p_boarding_ids uuid[], p_key text) returns jsonb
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
   where d.session_id = v_s.id and d.run_id = v_s.current_run_id and b.to_pos = v_s.station_idx and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id);
  v_res := jsonb_build_object('session_id', v_s.id, 'pos', v_s.station_idx, 'outcome', case when (v_calc ->> 'alighted')::integer = 0 then 'nothing_to_alight' else 'alighted' end,
    'alighted', (v_calc ->> 'alighted')::integer, 'completed_bookings', (v_calc ->> 'completed_bookings')::integer, 'still_due', v_left, 'replayed', false);
  perform app_private.shuttle_log(v_s.company_id, v_s.day_id, v_s.id, 'passengers.alighted', jsonb_build_object('result', v_res), null, btrim(p_key));
  return v_res;
end $$;

-- ======================= MANAGER: CLOSE EVERYONE STILL ABOARD =======================
create function public.shuttle_close_aboard(p_session uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_s public.shuttle_vehicle_sessions; v_res jsonb; v_calc jsonb; v_reason text := btrim(coalesce(p_reason, '')); v_company uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_reason) not between 3 and 300 then raise exception 'invalid input' using errcode = '22023'; end if;
  select ss.company_id into v_company from public.shuttle_vehicle_sessions ss where ss.id = p_session;       -- authorize BEFORE any lock (operate only)
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.operate') then raise exception 'session not found' using errcode = 'P0002'; end if;
  v_s := app_private.shuttle_begin(p_session, true, p_key);                                         -- operate only
  v_res := app_private.shuttle_replay(v_s.id, 'passengers.closed', p_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;
  if (select d.status from public.shuttle_operating_days d where d.id = v_s.day_id) <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if v_s.state not in ('arrived', 'loading') then raise exception 'not_arrived' using errcode = '23514'; end if;
  perform 1 from public.shuttle_runs r where r.id = v_s.current_run_id for update;
  v_calc := app_private.shuttle_alight_rows(v_s.id, null, 'manual_close');
  v_res := jsonb_build_object('session_id', v_s.id, 'pos', v_s.station_idx, 'outcome', case when (v_calc ->> 'alighted')::integer = 0 then 'nothing_to_alight' else 'closed' end,
    'alighted', (v_calc ->> 'alighted')::integer, 'completed_bookings', (v_calc ->> 'completed_bookings')::integer, 'replayed', false);
  perform app_private.shuttle_log(v_s.company_id, v_s.day_id, v_s.id, 'passengers.closed', jsonb_build_object('result', v_res, 'reason', v_reason), null, btrim(p_key));
  perform app_private.write_audit('company_user', v_s.company_id, 'shuttle_session.close_aboard', 'shuttle_session', v_s.id,
    jsonb_build_object('reason', v_reason, 'alighted', (v_calc ->> 'alighted')::integer, 'pos', v_s.station_idx));
  return v_res;
end $$;

-- ======================= MANIFEST (read) =======================
-- Operate/read staff, or the CURRENT driver of the session. Name + seats + from/to. No phone, no company settings, nothing of another session.
create function public.shuttle_driver_manifest(p_session uuid) returns jsonb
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

  select coalesce(jsonb_agg(jsonb_build_object('from_pos', g.seg_idx, 'free', greatest(g.capacity - g.confirmed_seats, 0)) order by g.seg_idx), '[]'::jsonb) into v_free
    from public.shuttle_run_segments g where g.run_id = s.current_run_id and g.seg_idx >= s.station_idx;

  return jsonb_build_object('session', jsonb_build_object('id', s.id, 'state', s.state, 'pos', s.station_idx, 'capacity', s.capacity, 'run_id', s.current_run_id, 'direction', v_run.direction,
      'station_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, s.station_idx), 'is_last_station', s.station_idx >= v_n - 1),
    'aboard', v_aboard, 'aboard_count', jsonb_array_length(v_aboard), 'boarding_here', v_here, 'alighting_by_station', v_next, 'free_ahead', v_free);
end $$;

revoke all on function public.shuttle_alight(uuid, uuid[], text), public.shuttle_close_aboard(uuid, text, text), public.shuttle_driver_manifest(uuid), public.shuttle_depart(uuid, text, text) from public, anon;
grant execute on function public.shuttle_alight(uuid, uuid[], text), public.shuttle_close_aboard(uuid, text, text), public.shuttle_driver_manifest(uuid), public.shuttle_depart(uuid, text, text) to authenticated;
