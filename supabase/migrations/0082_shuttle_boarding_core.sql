-- 0082: Continuous Shuttle, phase S5a - boarding core. Builds on 0074-0081. trips, scheduled tickets, boarding_events and board_ticket are NOT touched.
--
-- WHAT THIS ADDS
--   Table   shuttle_boardings         append-only, one row per boarded SEAT. unique(ticket_id): a seat boards once, even if code tried twice. via ticket | walk_in.
--   RPCs    shuttle_board_ticket(session, code, key)      scan one QR. Operate, or the CURRENT driver of that session. Refusals are ANSWERS, never errors:
--                                                          invalid_ticket | ticket_void | already_boarded | wrong_run | not_loading | loading_closed | wrong_station | day_closed.
--           shuttle_board_walk_in(session, booking, key)   board every seat of a WALK-IN booking in one call (a walk-in has no QR). Same permissions.
--   Changed app_private.shuttle_sweep_at_departure (0078) and public.shuttle_depart (0078): boarded passengers are respected, the UNSCANNED seats of a boarded booking are
--           voided at departure, and onboard_at_departure is a real head count. app_private.shuttle_ticket_drift (0079): understands partially boarded bookings.
--
-- RULES (plan sections 10, 11, 20)
--   * A code is read only as MALAKY:SHUTTLE:<20..200 chars of A-Za-z0-9_->. The scheduled-trip prefix, garbage, a null and a never-issued token all give the IDENTICAL
--     answer {outcome: invalid_ticket}: no oracle about what exists. Only the sha256 of the token is looked up, in the session's own company.
--   * The log never holds a token: a refusal or a boarding is stored as {outcome, fp, result}, fp = the first 16 hex of sha256(code), used only to tell "same key,
--     same ticket" (replay) from "same key, another ticket" (22023). Replays return the stored answer with replayed:true.
--   * Order of checks (first match answers): invalid_ticket, ticket_void, already_boarded, wrong_run, day_closed, not_loading, loading_closed, wrong_station.
--     A boarded ticket is already_boarded in ANY state (a double tap in transit is an answer, not an error); a void ticket is ticket_void at any station.
--   * Authorization happens BEFORE any lock is taken (a stranger cannot make us wait on someone else's session), and again after the lock (the driver may have been replaced).
--   * Lock order: day (share) -> session -> run -> booking -> ticket. Same as depart / decide / cancel, so scan vs depart vs cancel cannot deadlock.
--   * A scan never changes a segment counter. Seats are released only by a no-show or a cancel before boarding. Decision S5-D1: the seat of a boarded booking that
--     stayed behind (voided at departure) KEEPS its counter until S5b (alight), so a bus is never overbooked by a passenger who is in fact still aboard.
--
-- DEVIATIONS FROM THE PLAN (all intended)
--   * Boarding a walk-in is its own RPC (shuttle_board_walk_in) because a walk-in is created at the station and has no QR.
--   * Refusals are logged as events kind ticket.scan_refused WITH the idempotency key, so a retried refusal replays instead of counting twice.
--   * Passenger name (never phone) is returned to the scanner so the driver can look at the person. It is stored in the replay event, readable by shuttle.read like the booking.
--
-- EXISTING OBJECTS CHANGED: app_private.shuttle_sweep_at_departure, public.shuttle_depart, app_private.shuttle_ticket_drift (create or replace; shapes unchanged
--   except two more keys in the sweep/depart results: voided_tickets). Nothing else.
-- ROLLBACK (only while no boarding data matters): drop function public.shuttle_board_walk_in(uuid, uuid, text), public.shuttle_board_ticket(uuid, text, text),
--   app_private.shuttle_board_one(uuid, uuid, uuid, uuid, text); drop table public.shuttle_boardings; then re-create shuttle_sweep_at_departure + shuttle_depart from 0078 and
--   shuttle_ticket_drift from 0079.
-- RUNNER NOTE: apply before deploying the driver screens (S5e).
set search_path = public, extensions;

-- ======================= TABLE =======================
create table public.shuttle_boardings (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  ticket_id uuid not null,
  booking_id uuid not null,
  run_id uuid not null,
  session_id uuid not null,
  visit_id uuid not null,
  pos smallint not null check (pos >= 0),
  via text not null default 'ticket' check (via in ('ticket', 'walk_in')),
  boarded_by uuid references public.profiles(id) on delete set null,
  boarded_role text check (boarded_role is null or length(boarded_role) between 1 and 40),
  boarded_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (company_id, id),
  constraint shuttle_boardings_ticket_uq unique (ticket_id),
  constraint shuttle_boardings_ticket_fk foreign key (company_id, ticket_id) references public.shuttle_tickets(company_id, id) on delete restrict,
  constraint shuttle_boardings_booking_fk foreign key (company_id, booking_id) references public.shuttle_bookings(company_id, id) on delete restrict,
  constraint shuttle_boardings_run_fk foreign key (company_id, run_id) references public.shuttle_runs(company_id, id) on delete restrict,
  constraint shuttle_boardings_session_fk foreign key (company_id, session_id) references public.shuttle_vehicle_sessions(company_id, id) on delete restrict,
  constraint shuttle_boardings_visit_fk foreign key (company_id, visit_id) references public.shuttle_station_visits(company_id, id) on delete restrict
);
create index shuttle_boardings_booking_idx on public.shuttle_boardings (company_id, booking_id);
create index shuttle_boardings_run_idx on public.shuttle_boardings (company_id, run_id);
create index shuttle_boardings_session_idx on public.shuttle_boardings (company_id, session_id, boarded_at);
create index shuttle_boardings_visit_idx on public.shuttle_boardings (company_id, visit_id);

create trigger "000_tenant_guard" before insert or update on public.shuttle_boardings for each row execute function app_private.tenant_guard();
create trigger forbid_company_id_change before update on public.shuttle_boardings for each row execute function app_private.forbid_company_id_change();
create trigger forbid_modify_row before update or delete on public.shuttle_boardings for each row execute function app_private.forbid_modify();
create trigger forbid_modify_stmt before truncate on public.shuttle_boardings for each statement execute function app_private.forbid_modify();
alter table public.shuttle_boardings enable row level security;
revoke all on public.shuttle_boardings from public, anon, authenticated;
grant select on public.shuttle_boardings to authenticated;
create policy tenant_select on public.shuttle_boardings for select to authenticated using (app_private.has_permission(company_id, 'shuttle.read'));
create policy platform_select on public.shuttle_boardings for select to authenticated using (app_private.is_platform_user());

-- ======================= DRIFT (now understands partial boarding) =======================
-- confirmed: live tickets = seats. boarded: boarded tickets = boarding rows, and live tickets lie between "boarded" (unscanned seats voided at departure) and seats
-- (unscanned seats still valid before departure). Everything else: none.
create or replace function app_private.shuttle_ticket_drift() returns table (booking_id uuid, status text, seats smallint, live_tickets bigint)
language sql stable security definer set search_path = '' as $$
  select b.id, b.status, b.seats, count(t.id) filter (where t.status <> 'void')
  from public.shuttle_bookings b left join public.shuttle_tickets t on t.booking_id = b.id
  group by b.id, b.status, b.seats
  having case
    when b.status = 'boarded' then not (
           count(t.id) filter (where t.status <> 'void') between count(t.id) filter (where t.status = 'boarded') and b.seats
       and count(t.id) filter (where t.status = 'boarded') = (select count(*) from public.shuttle_boardings d where d.booking_id = b.id))
    when b.status = 'confirmed' then count(t.id) filter (where t.status <> 'void') <> b.seats
    else count(t.id) filter (where t.status <> 'void') <> 0 end
$$;

-- ======================= SWEEP (0078 + boarded passengers) =======================
create or replace function app_private.shuttle_sweep_at_departure(p_run uuid, p_company uuid, p_day uuid, p_session uuid, p_pos integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare b record; v_exp integer := 0; v_ns integer := 0; v_void integer := 0; v_k integer; v_ids jsonb := '[]'::jsonb;
begin
  for b in select x.id, x.status, x.from_pos, x.to_pos, x.seats from public.shuttle_bookings x
            where x.run_id = p_run and x.company_id = p_company and x.from_pos <= p_pos and x.status in ('requested', 'confirmed', 'boarded') order by x.id for update loop
    if b.status = 'requested' then
      update public.shuttle_bookings set status = 'expired' where id = b.id;
      v_exp := v_exp + 1;
    elsif b.status = 'confirmed' then
      perform app_private.shuttle_apply_segments(p_run, b.from_pos, b.to_pos, b.seats, -1);   -- nobody of this booking boarded: the seats are free again for the rest of the run
      update public.shuttle_bookings set status = 'no_show' where id = b.id;
      v_ns := v_ns + 1;
    else
      -- boarded: the seats that were NOT scanned cannot board any more. Voided, but their counters stay held (S5-D1) until S5b settles who is really aboard.
      update public.shuttle_tickets set status = 'void', voided_at = now() where booking_id = b.id and status = 'valid';
      get diagnostics v_k = row_count;
      v_void := v_void + v_k;
    end if;
    if jsonb_array_length(v_ids) < 30 then v_ids := v_ids || to_jsonb(b.id); end if;
  end loop;
  if v_exp + v_ns + v_void > 0 then
    insert into public.shuttle_events (company_id, day_id, session_id, kind, actor_id, actor_role, payload)
    values (p_company, p_day, p_session, 'booking.departure_sweep', auth.uid(), app_private.shuttle_actor_role(p_company),
            jsonb_build_object('run_id', p_run, 'pos', p_pos, 'expired', v_exp, 'no_show', v_ns, 'voided_tickets', v_void, 'booking_ids', v_ids));
  end if;
  return jsonb_build_object('expired', v_exp, 'no_show', v_ns, 'voided_tickets', v_void);
end $$;

-- ======================= DEPART (0078 + the real head count) =======================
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
   where bd.run_id = v_run.id and bd.company_id = v_s.company_id and b.from_pos <= v_s.station_idx and b.to_pos > v_s.station_idx;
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

-- ======================= BOARD ONE SEAT (shared by both RPCs; callers hold day -> session -> run -> booking -> ticket) =======================
create function app_private.shuttle_board_one(p_ticket uuid, p_booking uuid, p_session uuid, p_visit uuid, p_via text) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.shuttle_vehicle_sessions%rowtype;
begin
  select * into s from public.shuttle_vehicle_sessions x where x.id = p_session;
  insert into public.shuttle_boardings (company_id, ticket_id, booking_id, run_id, session_id, visit_id, pos, via, boarded_by, boarded_role)
  values (s.company_id, p_ticket, p_booking, s.current_run_id, s.id, p_visit, s.station_idx, p_via, auth.uid(), app_private.shuttle_actor_role(s.company_id));
  update public.shuttle_tickets set status = 'boarded' where id = p_ticket and status = 'valid';
  update public.shuttle_bookings set status = 'boarded' where id = p_booking and status = 'confirmed';
end $$;
revoke all on function app_private.shuttle_board_one(uuid, uuid, uuid, uuid, text) from public, anon, authenticated;

-- ======================= SCAN A TICKET =======================
create function public.shuttle_board_ticket(p_session uuid, p_code text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_code text := coalesce(p_code, ''); v_company uuid; s public.shuttle_vehicle_sessions%rowtype; d public.shuttle_operating_days%rowtype;
  r public.shuttle_runs%rowtype; tk public.shuttle_tickets%rowtype; b public.shuttle_bookings%rowtype; v_visit public.shuttle_station_visits%rowtype;
  v_fp text; v_hash bytea; v_tid uuid; v_ev record; v_res jsonb; v_out text; v_extra jsonb := '{}'::jsonb; v_boarded integer; v_name text; v_at timestamptz;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 then raise exception 'invalid input' using errcode = '22023'; end if;
  -- authorize BEFORE any lock: operate, or the driver of THIS session
  select ss.company_id into v_company from public.shuttle_vehicle_sessions ss where ss.id = p_session;
  if v_company is null or not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.board');
  s := app_private.shuttle_lock_session(p_session);                                          -- day (share) -> session
  if not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  v_fp := left(encode(sha256(convert_to(v_code, 'UTF8')), 'hex'), 16);

  select e.kind, e.payload into v_ev from public.shuttle_events e where e.session_id = s.id and e.idempotency_key = v_key;
  if found then
    if v_ev.kind not in ('ticket.boarded', 'ticket.scan_refused') or v_ev.payload ->> 'fp' is distinct from v_fp then
      raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    return (v_ev.payload -> 'result') || jsonb_build_object('replayed', true);
  end if;

  select * into d from public.shuttle_operating_days x where x.id = s.day_id;
  select * into r from public.shuttle_runs x where x.id = s.current_run_id;

  -- 1. what is this code? Only a well-formed shuttle token that exists in THIS company is a ticket. Everything else is the same answer.
  if v_code like 'MALAKY:SHUTTLE:%' and substr(v_code, 16) ~ '^[A-Za-z0-9_-]{20,200}$' then
    v_hash := app_private.ticket_token_hash(substr(v_code, 16));
    select t.id into v_tid from public.shuttle_tickets t where t.token_hash = v_hash and t.company_id = v_company;
  end if;
  if v_tid is null then v_out := 'invalid_ticket'; end if;

  if v_out is null then
    select * into tk from public.shuttle_tickets t where t.id = v_tid;
    select * into b from public.shuttle_bookings x where x.id = tk.booking_id;
    select * into v_visit from public.shuttle_station_visits v where v.session_id = s.id and v.run_id = r.id and v.station_idx = s.station_idx;
    if tk.status = 'void' or b.status not in ('confirmed', 'boarded') then v_out := 'ticket_void';
    elsif tk.status = 'boarded' then v_out := 'already_boarded';
    elsif tk.run_id is distinct from s.current_run_id then v_out := 'wrong_run';
    elsif d.status <> 'open' then v_out := 'day_closed';
    elsif s.state <> 'loading' then v_out := 'not_loading'; v_extra := jsonb_build_object('state', s.state);
    elsif v_visit.loading_closed_at is not null then v_out := 'loading_closed';
    elsif b.from_pos <> s.station_idx then
      v_out := 'wrong_station';
      v_extra := jsonb_build_object('expected_pos', b.from_pos, 'expected_name', app_private.shuttle_station_name(d.stations, r.direction, b.from_pos), 'here_pos', s.station_idx);
    end if;
  end if;

  if v_out is null then
    -- the ticket looks good: lock run -> booking -> ticket and look again (a cancel may have won the race while we looked)
    perform 1 from public.shuttle_runs x where x.id = r.id for update;
    select * into b from public.shuttle_bookings x where x.id = b.id for update;
    select * into tk from public.shuttle_tickets t where t.id = tk.id for update;
    if tk.status = 'void' or b.status not in ('confirmed', 'boarded') then v_out := 'ticket_void';
    elsif tk.status = 'boarded' then v_out := 'already_boarded';
    end if;
  end if;

  if v_out is null then
    perform app_private.shuttle_board_one(tk.id, b.id, s.id, v_visit.id, 'ticket');
    select count(*) into v_boarded from public.shuttle_boardings bd where bd.booking_id = b.id;
    select c.full_name into v_name from public.customers c where c.id = b.customer_id;
    v_res := jsonb_build_object('outcome', 'boarded', 'booking_id', b.id, 'ticket_index', tk.ticket_index, 'seats', b.seats, 'boarded_seats', v_boarded, 'complete', v_boarded >= b.seats,
      'passenger', v_name, 'from_name', app_private.shuttle_station_name(d.stations, r.direction, b.from_pos), 'to_name', app_private.shuttle_station_name(d.stations, r.direction, b.to_pos),
      'run_no', r.run_no, 'replayed', false);
    perform app_private.shuttle_log(s.company_id, s.day_id, s.id, 'ticket.boarded', jsonb_build_object('outcome', 'boarded', 'fp', v_fp, 'result', v_res), null, v_key);
    return v_res;
  end if;

  v_res := jsonb_build_object('outcome', v_out, 'replayed', false) || v_extra;
  if v_out = 'already_boarded' then
    select bd.boarded_at into v_at from public.shuttle_boardings bd where bd.ticket_id = tk.id;
    select c.full_name into v_name from public.customers c where c.id = b.customer_id;
    v_res := v_res || jsonb_build_object('boarded_at', v_at, 'ticket_index', tk.ticket_index, 'passenger', v_name, 'booking_id', b.id);
  end if;
  -- the refusal is logged WITHOUT the code (outcome + fingerprint only); the key makes a retry of the same refusal a replay
  perform app_private.shuttle_log(s.company_id, s.day_id, s.id, 'ticket.scan_refused', jsonb_build_object('outcome', v_out, 'fp', v_fp, 'result', v_res), null, v_key);
  return v_res;
end $$;

-- ======================= BOARD A WALK-IN (all its seats) =======================
create function public.shuttle_board_walk_in(p_session uuid, p_booking uuid, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_company uuid; s public.shuttle_vehicle_sessions%rowtype; d public.shuttle_operating_days%rowtype; r public.shuttle_runs%rowtype;
  b public.shuttle_bookings%rowtype; v_visit public.shuttle_station_visits%rowtype; v_fp text; v_ev record; v_res jsonb; v_out text; v_extra jsonb := '{}'::jsonb; k record; v_boarded integer;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or p_booking is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select ss.company_id into v_company from public.shuttle_vehicle_sessions ss where ss.id = p_session;
  if v_company is null or not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.board');
  s := app_private.shuttle_lock_session(p_session);
  if not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  v_fp := left(encode(sha256(convert_to(p_booking::text, 'UTF8')), 'hex'), 16);
  select e.kind, e.payload into v_ev from public.shuttle_events e where e.session_id = s.id and e.idempotency_key = v_key;
  if found then
    if v_ev.kind not in ('ticket.walk_in_boarded', 'ticket.scan_refused') or v_ev.payload ->> 'fp' is distinct from v_fp then
      raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    return (v_ev.payload -> 'result') || jsonb_build_object('replayed', true);
  end if;
  select * into d from public.shuttle_operating_days x where x.id = s.day_id;
  select * into r from public.shuttle_runs x where x.id = s.current_run_id;
  select * into b from public.shuttle_bookings x where x.id = p_booking and x.company_id = v_company;
  select * into v_visit from public.shuttle_station_visits v where v.session_id = s.id and v.run_id = r.id and v.station_idx = s.station_idx;

  if b.id is null then v_out := 'booking_not_found';
  elsif b.source <> 'walk_in' then v_out := 'not_walk_in';
  elsif b.run_id is distinct from s.current_run_id then v_out := 'wrong_run';
  elsif b.status = 'boarded' then v_out := 'already_boarded';
  elsif b.status <> 'confirmed' then v_out := 'ticket_void';
  elsif d.status <> 'open' then v_out := 'day_closed';
  elsif s.state <> 'loading' then v_out := 'not_loading'; v_extra := jsonb_build_object('state', s.state);
  elsif v_visit.loading_closed_at is not null then v_out := 'loading_closed';
  elsif b.from_pos <> s.station_idx then
    v_out := 'wrong_station';
    v_extra := jsonb_build_object('expected_pos', b.from_pos, 'expected_name', app_private.shuttle_station_name(d.stations, r.direction, b.from_pos), 'here_pos', s.station_idx);
  end if;

  if v_out is null then
    perform 1 from public.shuttle_runs x where x.id = r.id for update;                      -- run -> booking -> tickets
    select * into b from public.shuttle_bookings x where x.id = b.id for update;
    if b.status <> 'confirmed' then v_out := case when b.status = 'boarded' then 'already_boarded' else 'ticket_void' end; end if;
  end if;

  if v_out is null then
    for k in select t.id from public.shuttle_tickets t where t.booking_id = b.id and t.status = 'valid' order by t.ticket_index for update loop
      perform app_private.shuttle_board_one(k.id, b.id, s.id, v_visit.id, 'walk_in');
    end loop;
    select count(*) into v_boarded from public.shuttle_boardings bd where bd.booking_id = b.id;
    v_res := jsonb_build_object('outcome', 'boarded', 'booking_id', b.id, 'seats', b.seats, 'boarded_seats', v_boarded, 'complete', v_boarded >= b.seats,
      'from_name', app_private.shuttle_station_name(d.stations, r.direction, b.from_pos), 'to_name', app_private.shuttle_station_name(d.stations, r.direction, b.to_pos),
      'run_no', r.run_no, 'replayed', false);
    perform app_private.shuttle_log(s.company_id, s.day_id, s.id, 'ticket.walk_in_boarded', jsonb_build_object('outcome', 'boarded', 'fp', v_fp, 'result', v_res), null, v_key);
    return v_res;
  end if;
  v_res := jsonb_build_object('outcome', v_out, 'replayed', false) || v_extra;
  perform app_private.shuttle_log(s.company_id, s.day_id, s.id, 'ticket.scan_refused', jsonb_build_object('outcome', v_out, 'fp', v_fp, 'result', v_res), null, v_key);
  return v_res;
end $$;

revoke all on function public.shuttle_board_ticket(uuid, text, text) from public, anon;
revoke all on function public.shuttle_board_walk_in(uuid, uuid, text) from public, anon;
grant execute on function public.shuttle_board_ticket(uuid, text, text) to authenticated;
grant execute on function public.shuttle_board_walk_in(uuid, uuid, text) to authenticated;
