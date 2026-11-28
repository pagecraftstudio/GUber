-- 0079: Continuous Shuttle, slice S4c - tickets (one per seat, rotating display token) and walk-ins. Builds on 0074-0078.
-- trips, bookings, tickets, boarding_events and board_ticket / scan_identity (the scheduled-trip world) are NOT touched.
--
-- WHAT THIS ADDS
--   Table   shuttle_tickets   one row per SEAT of a confirmed booking: hash only (sha256 of a random token, same helper as 0014), status valid | boarded | void.
--                             The raw token never exists in the database. Staff read metadata through column grants that exclude the hash.
--   Trigger shuttle_tickets_sync on shuttle_bookings: a booking that becomes CONFIRMED (decide, walk-in, anything) gets exactly `seats` tickets IN THE SAME
--                             TRANSACTION; a confirmed booking that becomes cancelled / no_show has its still-valid tickets voided.
--                             A trigger, not a copy of decide: S4a stays untouched and every present and future path to 'confirmed' is covered.
--   RPCs    shuttle_my_ticket_qr(booking)   customer. Returns one row per seat; every call for a valid seat issues a FRESH token and invalidates the previous
--                                           one (a screenshot goes stale). Payload prefix MALAKY:SHUTTLE:, distinct from MALAKY:TICKET: of scheduled trips.
--           shuttle_add_walk_in(session, to_pos, seats, key)   vehicle side. A passenger standing at the bus: confirmed booking from the CURRENT loading
--                                           station, capacity checked with the same writer as decide, tickets issued by the trigger.
--   Check   app_private.shuttle_ticket_drift(): bookings whose live tickets differ from their seats. Must be empty.
--   Fix     the four S4a/S4b public wrappers (staff decide, staff cancel, customer request, customer cancel) take the DAY row FOR SHARE before the impl locks
--           run -> booking. Without it they deadlock against shuttle_cancel_day (day -> run): seen in the S4a capacity race, where cancel_day was the victim
--           (40P01) while the script still printed PASS. Same behaviour otherwise.
--
-- RULES
--   * A ticket is the proof of a SEAT, not of a person: seats = tickets. Cancelled, no-show, rejected and expired bookings hold no valid ticket.
--   * A shuttle token can never be accepted by board_ticket / scan_identity: different table, different prefix. (Tested.)
--   * Walk-in: allowed while the bus is LOADING at a station and loading is not closed; the passenger boards HERE (from = the bus's position) and goes to a
--     later position of the run. It is a capacity decision like confirm: if the hops do not have the seats the answer is {outcome:'no_capacity'}, not an error.
--     Who: shuttle.operate (owner, manager, operations) or the DRIVER of the session (shuttle.drive + is_my_shuttle_driver), like every vehicle action.
--     Lock order is the vehicle one: day (share) -> session -> run -> booking. Same key again returns the same booking.
--   * Until S5 ships boarding, a walk-in is a confirmed booking like any other: the departure sweep (0078) turns it into no_show if nobody boarded it.
--     Do not enable feature_shuttle_ops for real passengers before S5.
--
-- NOT HERE: scanning and boarding (S5), fare / amount due and payment (S6), screens (S4d, S4e), notifications (S8).
-- EXISTING OBJECTS CHANGED: the four public wrappers named above (day lock added). app_private.rate_limit_policies gets one row. Nothing else.
--
-- ROLLBACK (only while no shuttle tickets matter):
--   delete from app_private.rate_limit_policies where bucket = 'shuttle.walkin';
--   re-create the four wrappers from 0077 / 0078;
--   drop function public.shuttle_add_walk_in(uuid, integer, integer, text), public.shuttle_my_ticket_qr(uuid), app_private.shuttle_my_ticket_qr_impl(uuid),
--     app_private.shuttle_ticket_drift();
--   drop trigger shuttle_tickets_sync on public.shuttle_bookings; drop function app_private.shuttle_tickets_sync();
--   drop function app_private.shuttle_ticket_guard(); drop table public.shuttle_tickets;
-- RUNNER NOTE: apply before deploying any code that calls these RPCs.
set search_path = public, extensions;

-- ======================= LOCK-ORDER FIX: DAY FIRST =======================
create or replace function public.shuttle_decide_booking(p_booking_id uuid, p_decision text, p_key text, p_reason text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_company uuid; v_day uuid;
begin
  perform app_private.rate_limit_hit('shuttle.decide');
  select bk.company_id, bk.day_id into v_company, v_day from public.shuttle_bookings bk where bk.id = p_booking_id;
  if v_company is not null and app_private.has_permission(v_company, 'shuttle.confirm') then
    perform 1 from public.shuttle_operating_days d where d.id = v_day for share;          -- day -> run -> booking, like every other shuttle writer
  end if;
  return app_private.shuttle_decide_booking_impl(p_booking_id, p_decision, p_key, p_reason);
end $$;

create or replace function public.shuttle_cancel_booking(p_booking_id uuid, p_key text, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_company uuid; v_day uuid;
begin
  perform app_private.rate_limit_hit('shuttle.decide');
  select bk.company_id, bk.day_id into v_company, v_day from public.shuttle_bookings bk where bk.id = p_booking_id;
  if v_company is not null and app_private.has_permission(v_company, 'shuttle.confirm') then
    perform 1 from public.shuttle_operating_days d where d.id = v_day for share;
  end if;
  return app_private.shuttle_cancel_booking_impl(p_booking_id, p_key, p_reason);
end $$;

create or replace function public.shuttle_request_booking(p_run_id uuid, p_from_pos integer, p_to_pos integer, p_seats integer, p_full_name text, p_phone text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_day uuid;
begin
  perform app_private.rate_limit_hit('shuttle.request');
  if auth.uid() is not null then
    select r.day_id into v_day from public.shuttle_runs r where r.id = p_run_id;
    if v_day is not null then perform 1 from public.shuttle_operating_days d where d.id = v_day for share; end if;
  end if;
  return app_private.shuttle_request_booking_impl(p_run_id, p_from_pos, p_to_pos, p_seats, p_full_name, p_phone, p_key);
end $$;

create or replace function public.shuttle_cancel_my_booking(p_booking_id uuid, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_day uuid;
begin
  perform app_private.rate_limit_hit('shuttle.request');
  select b.day_id into v_day from public.shuttle_bookings b where b.id = p_booking_id and b.customer_id in (select app_private.my_customer_ids());
  if v_day is not null then perform 1 from public.shuttle_operating_days d where d.id = v_day for share; end if;
  return app_private.shuttle_cancel_my_booking_impl(p_booking_id, p_key);
end $$;

-- ======================= TICKETS =======================
create table public.shuttle_tickets (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  booking_id uuid not null,
  run_id uuid not null,
  ticket_index smallint not null check (ticket_index between 1 and 20),
  token_hash bytea not null check (octet_length(token_hash) = 32),
  token_issued_at timestamptz,
  status text not null default 'valid' check (status in ('valid', 'boarded', 'void')),
  voided_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (company_id, id),
  constraint shuttle_tickets_booking_index_uq unique (booking_id, ticket_index),
  constraint shuttle_tickets_hash_uq unique (token_hash),
  constraint shuttle_tickets_void_shape check ((status = 'void') = (voided_at is not null)),
  constraint shuttle_tickets_booking_fk foreign key (company_id, booking_id) references public.shuttle_bookings(company_id, id) on delete restrict,
  constraint shuttle_tickets_run_fk foreign key (company_id, run_id) references public.shuttle_runs(company_id, id) on delete restrict
);
create index shuttle_tickets_booking_idx on public.shuttle_tickets (company_id, booking_id);
create index shuttle_tickets_run_status_idx on public.shuttle_tickets (company_id, run_id, status);

-- identity never changes; a token changes only while the ticket is valid (display rotation); status moves valid -> boarded | void, boarded -> void
create function app_private.shuttle_ticket_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.id is distinct from old.id or new.company_id is distinct from old.company_id or new.booking_id is distinct from old.booking_id
     or new.run_id is distinct from old.run_id or new.ticket_index is distinct from old.ticket_index or new.created_at is distinct from old.created_at then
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
revoke all on function app_private.shuttle_ticket_guard() from public, anon, authenticated;

create trigger "000_tenant_guard" before insert or update on public.shuttle_tickets for each row execute function app_private.tenant_guard();
create trigger forbid_company_id_change before update on public.shuttle_tickets for each row execute function app_private.forbid_company_id_change();
create trigger set_updated_at before update on public.shuttle_tickets for each row execute function app_private.set_updated_at();
create trigger shuttle_ticket_guard before update on public.shuttle_tickets for each row execute function app_private.shuttle_ticket_guard();
create trigger forbid_modify_row before delete on public.shuttle_tickets for each row execute function app_private.forbid_modify();
create trigger forbid_modify_stmt before truncate on public.shuttle_tickets for each statement execute function app_private.forbid_modify();

-- no client ever writes this table; staff read metadata only (never the hash); customers go through shuttle_my_ticket_qr
alter table public.shuttle_tickets enable row level security;
revoke all on public.shuttle_tickets from public, anon, authenticated;
grant select (id, company_id, booking_id, run_id, ticket_index, status, voided_at, created_at, updated_at) on public.shuttle_tickets to authenticated;
create policy tenant_select on public.shuttle_tickets for select to authenticated using (app_private.has_permission(company_id, 'shuttle.read'));
create policy platform_select on public.shuttle_tickets for select to authenticated using (app_private.is_platform_user());

-- confirmed -> `seats` tickets in the same transaction; leaving confirmed by cancel / no-show voids what is still valid
create function app_private.shuttle_tickets_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      insert into public.shuttle_tickets (company_id, booking_id, run_id, ticket_index, token_hash)
      select new.company_id, new.id, new.run_id, g, app_private.ticket_token_hash(app_private.new_ticket_token()) from generate_series(1, new.seats) g;
    end if;
  elsif new.status is distinct from old.status then            -- UPDATE OF status
    if new.status = 'confirmed' then
      insert into public.shuttle_tickets (company_id, booking_id, run_id, ticket_index, token_hash)
      select new.company_id, new.id, new.run_id, g, app_private.ticket_token_hash(app_private.new_ticket_token()) from generate_series(1, new.seats) g;
    elsif old.status = 'confirmed' and new.status in ('cancelled', 'no_show') then
      update public.shuttle_tickets set status = 'void', voided_at = now() where booking_id = new.id and status = 'valid';
    end if;
  end if;
  return new;
end $$;
revoke all on function app_private.shuttle_tickets_sync() from public, anon, authenticated;
create trigger shuttle_tickets_sync after insert or update of status on public.shuttle_bookings for each row execute function app_private.shuttle_tickets_sync();

-- bookings confirmed before this migration (development data only: nothing ships before S5) get their tickets now
insert into public.shuttle_tickets (company_id, booking_id, run_id, ticket_index, token_hash)
select b.company_id, b.id, b.run_id, g, app_private.ticket_token_hash(app_private.new_ticket_token())
from public.shuttle_bookings b cross join lateral generate_series(1, b.seats) g
where b.status = 'confirmed' and not exists (select 1 from public.shuttle_tickets t where t.booking_id = b.id);

-- bookings whose live (valid or boarded) tickets differ from what they should have. Empty = healthy.
create function app_private.shuttle_ticket_drift() returns table (booking_id uuid, status text, seats smallint, live_tickets bigint)
language sql stable security definer set search_path = '' as $$
  select b.id, b.status, b.seats, count(t.id) filter (where t.status <> 'void')
  from public.shuttle_bookings b left join public.shuttle_tickets t on t.booking_id = b.id
  group by b.id, b.status, b.seats
  having count(t.id) filter (where t.status <> 'void') <> case when b.status in ('confirmed', 'boarded') then b.seats else 0 end
$$;
revoke all on function app_private.shuttle_ticket_drift() from public, anon, authenticated;

-- ======================= CUSTOMER: SHOW MY TICKETS =======================
-- One row per live seat. A valid seat gets a FRESH token (the previous one stops working); a boarded seat is listed without a payload.
create function app_private.shuttle_my_ticket_qr_impl(p_booking uuid) returns table (ticket_id uuid, ticket_index smallint, status text, qr_payload text)
language plpgsql security definer set search_path = '' as $$
declare b public.shuttle_bookings%rowtype; k record; v_token text; v_ok boolean;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into b from public.shuttle_bookings x where x.id = p_booking and x.customer_id in (select app_private.my_customer_ids());
  if not found then raise exception 'booking not found' using errcode = 'P0002'; end if;
  select (b.status in ('confirmed', 'boarded') and r.status in ('planned', 'active') and d.status = 'open') into v_ok
    from public.shuttle_runs r join public.shuttle_operating_days d on d.id = r.day_id where r.id = b.run_id;
  if v_ok is not true then raise exception 'tickets are not available for this booking' using errcode = '23514'; end if;
  for k in select tk.id, tk.ticket_index, tk.status from public.shuttle_tickets tk
            where tk.booking_id = b.id and tk.company_id = b.company_id and tk.status in ('valid', 'boarded') order by tk.ticket_index for update of tk loop
    ticket_id := k.id; ticket_index := k.ticket_index; status := k.status; qr_payload := null;
    if k.status = 'valid' then
      v_token := app_private.new_ticket_token();
      update public.shuttle_tickets set token_hash = app_private.ticket_token_hash(v_token), token_issued_at = now() where id = k.id;
      qr_payload := 'MALAKY:SHUTTLE:' || v_token;
    end if;
    return next;
  end loop;
end $$;
revoke all on function app_private.shuttle_my_ticket_qr_impl(uuid) from public, anon, authenticated;

create function public.shuttle_my_ticket_qr(p_booking_id uuid) returns table (ticket_id uuid, ticket_index smallint, status text, qr_payload text)
language plpgsql security definer set search_path = '' as $$
begin
  perform app_private.rate_limit_hit('ticket.qr');
  return query select q.ticket_id, q.ticket_index, q.status, q.qr_payload from app_private.shuttle_my_ticket_qr_impl(p_booking_id) q;
end $$;

-- ======================= WALK-IN =======================
insert into app_private.rate_limit_policies (bucket, window_seconds, max_hits, description)
values ('shuttle.walkin', 60, 60, 'shuttle walk-ins per user per minute (a bus fills quickly at a busy station)');

create function public.shuttle_add_walk_in(p_session uuid, p_to_pos integer, p_seats integer, p_key text) returns jsonb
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

revoke all on function public.shuttle_my_ticket_qr(uuid), public.shuttle_add_walk_in(uuid, integer, integer, text) from public, anon;
grant execute on function public.shuttle_my_ticket_qr(uuid), public.shuttle_add_walk_in(uuid, integer, integer, text) to authenticated;
