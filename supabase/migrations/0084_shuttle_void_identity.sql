-- 0084: Continuous Shuttle, phase S5c - void boarding, MASAR identity card, old subscription paths closed to shuttle plans. Builds on 0074-0083.
--
-- WHAT THIS ADDS
--   RPC  shuttle_void_boarding(boarding, reason, key)   MANAGER (shuttle.operate) only. Corrects a boarding recorded by mistake. Stored as an alighting of kind 'void' at the
--                                                       boarding's own visit, so the head count, the manifest, the aboard guard and alight all stop counting the seat with no rewrite.
--                                                       The ticket becomes void (a voided seat cannot be scanned again; board the person as a walk-in instead). Reason 3..300, audited.
--                                                       When the LAST seat aboard of a booking is voided the booking ends: no_show if every seat was voided, completed otherwise; its
--                                                       counters are released and any still-valid ticket of it is voided. Entitlement restore is S6 (there is no entitlement yet).
--   RPC  shuttle_scan_identity(session, code)           read card for a MASAR QR (MQ1.*) or a typed MSR- id, while the bus is LOADING. Name only when the person is a customer of THIS
--                                                       company, never a phone. Says whether they hold a booking on this run and where it starts. It boards nothing and consumes nothing.
--   Guard  shuttle_booking_guard gains boarded -> no_show (create or replace, 0077 body + one pair).
--   Check  shuttle_alightings.kind accepts 'void'.
--   Drift  shuttle_ticket_drift: a voided boarded seat is a void ticket that still has its boarding row.
--   Triggers route_subscription_scans and bookings refuse a subscription whose plan.model is 'shuttle_pair' (defence for plan section 20; scan_route_subscription and
--            create_my_subscriber_booking are NOT rewritten, the trigger fires on the row they insert). Today no such plan can exist; S6 creates them.
--
-- RULES
--   * Void is for a seat still ABOARD (not alighted, not already voided): refusal 'not_aboard'. Day must be open: 'day is not open'. Same keys replay (replayed:true).
--   * identity card refusals: 'invalid code' (P0002, also for a ticket code: tickets go through shuttle_board_ticket), qr_expired / not_loading / unknown_id / no_booking /
--     booking_elsewhere / already_boarded / booking_here are ANSWERS. Authorization before anything is read; no lock is taken (it is a read).
--   * Lock order for void: day (share) -> session -> run -> booking. Same as every writer.
--
-- NOT HERE: boarding by MASAR (the card only says who and what; S6 decides entitlement), payment, screens (S5e/S5f).
-- ROLLBACK: drop trigger "010_no_shuttle_plan" on public.route_subscription_scans; drop trigger "010_no_shuttle_plan" on public.bookings; drop function app_private.shuttle_plan_use_guard();
--   drop function public.shuttle_scan_identity(uuid, text), public.shuttle_void_boarding(uuid, text, text);
--   alter table public.shuttle_alightings drop constraint shuttle_alightings_kind_check, add constraint shuttle_alightings_kind_check check (kind in ('normal','manual_close','auto_close'));
--   (only when no 'void' row exists) then re-create shuttle_booking_guard from 0077 and shuttle_ticket_drift from 0083.
-- RUNNER NOTE: apply before deploying the driver screens (S5e).
set search_path = public, extensions;

-- ======================= SMALL CHANGES TO EXISTING OBJECTS =======================
alter table public.shuttle_alightings drop constraint shuttle_alightings_kind_check;
alter table public.shuttle_alightings add constraint shuttle_alightings_kind_check check (kind in ('normal', 'manual_close', 'auto_close', 'void'));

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
  if new.day_id is distinct from old.day_id or new.run_id is distinct from old.run_id or new.customer_id is distinct from old.customer_id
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

create or replace function app_private.shuttle_ticket_drift() returns table (booking_id uuid, status text, seats smallint, live_tickets bigint)
language sql stable security definer set search_path = '' as $$
  select b.id, b.status, b.seats, count(t.id) filter (where t.status <> 'void')
  from public.shuttle_bookings b left join public.shuttle_tickets t on t.booking_id = b.id
  group by b.id, b.status, b.seats
  having case
    when b.status in ('boarded', 'completed') then not (
           count(t.id) filter (where t.status <> 'void') between count(t.id) filter (where t.status = 'boarded') and b.seats
       and count(t.id) filter (where t.status = 'boarded')
           + count(t.id) filter (where t.status = 'void' and exists (select 1 from public.shuttle_boardings d where d.ticket_id = t.id))
           = (select count(*) from public.shuttle_boardings d where d.booking_id = b.id))
    when b.status = 'confirmed' then count(t.id) filter (where t.status <> 'void') <> b.seats
    else count(t.id) filter (where t.status <> 'void') <> 0 end
$$;

-- ======================= OLD SUBSCRIPTION PATHS REFUSE SHUTTLE PLANS =======================
create function app_private.shuttle_plan_use_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.subscription_id is not null and exists (
       select 1 from public.route_subscriptions s join public.route_plans pl on pl.company_id = s.company_id and pl.id = s.plan_id
        where s.company_id = new.company_id and s.id = new.subscription_id and pl.model = 'shuttle_pair') then
    raise exception 'a shuttle subscription is not valid on scheduled trips' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function app_private.shuttle_plan_use_guard() from public, anon, authenticated;
create trigger "010_no_shuttle_plan" before insert on public.route_subscription_scans for each row execute function app_private.shuttle_plan_use_guard();
create trigger "010_no_shuttle_plan" before insert or update of subscription_id on public.bookings for each row execute function app_private.shuttle_plan_use_guard();

-- ======================= VOID A BOARDING =======================
create function public.shuttle_void_boarding(p_boarding uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_reason text := btrim(coalesce(p_reason, '')); v_session uuid; v_company uuid; v_s public.shuttle_vehicle_sessions; v_res jsonb;
  bd public.shuttle_boardings%rowtype; b public.shuttle_bookings%rowtype; v_left bigint; v_other_alight bigint; v_end text := null; v_voided_tickets integer := 0;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_reason) not between 3 and 300 or p_boarding is null then raise exception 'invalid input' using errcode = '22023'; end if;
  -- authorize BEFORE any lock (operate only)
  select d.session_id, d.company_id into v_session, v_company from public.shuttle_boardings d where d.id = p_boarding;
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

-- ======================= MASAR IDENTITY CARD =======================
create function public.shuttle_scan_identity(p_session uuid, p_code text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := btrim(coalesce(p_code, '')); s public.shuttle_vehicle_sessions%rowtype; v_day public.shuttle_operating_days%rowtype; v_run public.shuttle_runs%rowtype;
  v_ver jsonb; v_masar text; v_kind text; v_verified boolean := true; v_prof public.profiles%rowtype; v_related boolean := false; b record;
  v_verdict text; v_boarded integer := 0; v_valid integer := 0; v_book jsonb := null;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into s from public.shuttle_vehicle_sessions x where x.id = p_session;
  if not found or not (app_private.has_permission(s.company_id, 'shuttle.operate')
       or (app_private.has_permission(s.company_id, 'shuttle.drive') and app_private.is_my_shuttle_driver(s.company_id, s.id))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.board');
  select * into v_day from public.shuttle_operating_days d where d.id = s.day_id;
  if v_day.status <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if s.state <> 'loading' then return jsonb_build_object('verdict', 'not_loading', 'kind', null, 'verified', null, 'student', null, 'booking', null); end if;

  if left(v_code, 4) = 'MQ1.' then
    v_kind := 'qr'; v_ver := app_private.verify_masar_qr(v_code);
    if v_ver ->> 'state' = 'invalid' then raise exception 'invalid code' using errcode = 'P0002'; end if;
    if v_ver ->> 'state' = 'expired' then
      return jsonb_build_object('verdict', 'qr_expired', 'kind', v_kind, 'verified', true, 'student', null, 'booking', null);
    end if;
    v_masar := v_ver ->> 'masar_id';
  elsif upper(v_code) ~ '^MSR-[2-9A-HJ-NP-Z]{4}-[2-9A-HJ-NP-Z]{4}$' then
    v_kind := 'masar_id'; v_verified := false; v_masar := upper(v_code);
  else
    raise exception 'invalid code' using errcode = 'P0002';
  end if;

  select * into v_prof from public.profiles p where p.masar_id = v_masar and p.is_active;
  if not found then
    v_verdict := 'unknown_id';
  else
    select exists (select 1 from public.customers c where c.company_id = s.company_id and c.user_id = v_prof.id) into v_related;
    select x.id, x.status, x.seats, x.from_pos, x.to_pos into b
      from public.shuttle_bookings x join public.customers c on c.company_id = x.company_id and c.id = x.customer_id
     where x.company_id = s.company_id and x.run_id = s.current_run_id and c.user_id = v_prof.id and x.status in ('confirmed', 'boarded')
     order by (x.from_pos = s.station_idx) desc, x.id limit 1;
    if b.id is null then v_verdict := 'no_booking';
    else
      select * into v_run from public.shuttle_runs r where r.id = s.current_run_id;
      select count(*) into v_boarded from public.shuttle_boardings d where d.booking_id = b.id;
      select count(*) into v_valid from public.shuttle_tickets t where t.booking_id = b.id and t.status = 'valid';
      v_book := jsonb_build_object('booking_id', b.id, 'status', b.status, 'seats', b.seats, 'boarded_seats', v_boarded, 'valid_seats', v_valid,
        'from_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, b.from_pos), 'to_name', app_private.shuttle_station_name(v_day.stations, v_run.direction, b.to_pos));
      v_verdict := case when b.from_pos <> s.station_idx then 'booking_elsewhere' when v_valid = 0 and v_boarded > 0 then 'already_boarded' else 'booking_here' end;
    end if;
  end if;

  perform app_private.write_audit('company_user', s.company_id, 'shuttle_session.identity_scanned', 'shuttle_session', s.id,
    jsonb_build_object('verdict', v_verdict, 'code_kind', v_kind, 'verified', v_verified));
  return jsonb_build_object('verdict', v_verdict, 'kind', v_kind, 'verified', v_verified,
    'student', case when v_related then jsonb_build_object('name', v_prof.full_name, 'masar_id', v_masar) when v_masar is not null then jsonb_build_object('name', null, 'masar_id', v_masar) end,
    'booking', v_book);
end $$;

revoke all on function public.shuttle_void_boarding(uuid, text, text), public.shuttle_scan_identity(uuid, text) from public, anon;
grant execute on function public.shuttle_void_boarding(uuid, text, text), public.shuttle_scan_identity(uuid, text) to authenticated;
