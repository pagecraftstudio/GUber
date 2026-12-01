-- 0087: Continuous Shuttle S6a - student pass entitlements, boarding by MASAR, restore on void. Builds on 0074-0086.
--
-- DECISIONS (owner, 2026-11-30)
--   S-D1  A shuttle pass IS a route_subscriptions row whose plan has model = 'shuttle_pair'. Purchase and approval reuse request_route_subscription / decide_route_subscription unchanged.
--   S-D2  A pass holds exactly two entitlements: outbound and return. The one a ride consumes is decided ONLY by the run's direction against shuttle_services.outbound_direction
--         (never by station names, station count, boarding or alighting station). It is consumed once, when the passenger successfully boards - not at request or confirm.
--   S-D5  No entitlement at boarding = refused (outcome no_entitlement). The cash-fare fallback (driver or manager authorises, with a payment method from settings) is S6b.
--
-- WHAT
--   shuttle_bookings        + subscription_id, payment_mode ('cash' default | 'subscription'); a subscription booking is one seat.
--   shuttle_entitlements    one row per (subscription, direction): available | consumed | void. consumed_by_boarding_id UNIQUE = never consumed twice.
--   shuttle_entitlement_events  append-only balance history: granted | consumed | void | restored.
--   trigger on route_subscriptions.status: active -> grant 2 rows (shuttle plans only); expired | cancelled -> void the unused ones (covers the expiry job and revoke).
--   trigger on shuttle_alightings kind 'void' (a manager voided a boarding, 0084): the entitlement that boarding consumed becomes available again.
--   shuttle_create_plan     the first RPC that can create a shuttle_pair plan (shuttle.config; the route must have a live shuttle service).
--   shuttle_board_masar     driver or staff boards a pass holder by MASAR QR / typed MASAR id: finds the live pass, checks capacity like a walk-in, creates the 1-seat booking,
--                           boards it and consumes the entitlement in ONE transaction. Business answers are outcomes: boarded, unknown_id, qr_expired, no_subscription, no_entitlement,
--                           already_boarded, no_capacity, not_loading, loading_closed, day_closed. Lock order: day -> session -> run -> entitlement (skip locked).
--   shuttle_boardings.via   + 'masar'.
-- NOT HERE: cash fare / payment ledger (S6b), request-with-pass by the customer, screens and the student balance (S6c).
-- SHORTCUT: a pass holder whose phone already belongs to another customer row of the company gets a booking without a customer link (shown as Walk-in).
-- ROLLBACK: drop triggers shuttle_entitlements_sync (route_subscriptions) and shuttle_entitlement_restore (shuttle_alightings); drop functions public.shuttle_board_masar(uuid,text,integer,text),
--   public.shuttle_create_plan(uuid,text,numeric,text,integer,date,date), app_private.shuttle_entitlements_sync(), app_private.shuttle_entitlement_restore(); drop tables
--   shuttle_entitlement_events, shuttle_entitlements (only while empty); alter shuttle_bookings drop columns payment_mode, subscription_id; restore the via check of 0082.
set search_path = public, extensions;

-- ======================= EXISTING TABLES, ADDITIVE =======================
alter table public.shuttle_boardings drop constraint shuttle_boardings_via_check;
alter table public.shuttle_boardings add constraint shuttle_boardings_via_check check (via in ('ticket', 'walk_in', 'masar'));

alter table public.shuttle_bookings add column subscription_id uuid, add column payment_mode text not null default 'cash' check (payment_mode in ('cash', 'subscription'));
alter table public.shuttle_bookings add constraint shuttle_bookings_pass_shape check ((payment_mode = 'subscription') = (subscription_id is not null) and (subscription_id is null or seats = 1));
alter table public.shuttle_bookings add constraint shuttle_bookings_subscription_fk foreign key (company_id, subscription_id) references public.route_subscriptions(company_id, id) on delete restrict;
create index shuttle_bookings_subscription_idx on public.shuttle_bookings (company_id, subscription_id) where subscription_id is not null;

-- ======================= ENTITLEMENTS =======================
create table public.shuttle_entitlements (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  subscription_id uuid not null,
  direction text not null check (direction in ('outbound', 'return')),
  status text not null default 'available' check (status in ('available', 'consumed', 'void')),
  consumed_by_boarding_id uuid,
  consumed_at timestamptz,
  voided_at timestamptz,
  void_reason text check (void_reason is null or length(void_reason) <= 60),
  created_at timestamptz not null default now(),
  unique (company_id, id),
  constraint shuttle_entitlements_one_per_direction unique (subscription_id, direction),
  constraint shuttle_entitlements_boarding_uq unique (consumed_by_boarding_id),
  constraint shuttle_entitlements_shape check ((status = 'consumed') = (consumed_by_boarding_id is not null)),
  constraint shuttle_entitlements_subscription_fk foreign key (company_id, subscription_id) references public.route_subscriptions(company_id, id) on delete restrict,
  constraint shuttle_entitlements_boarding_fk foreign key (company_id, consumed_by_boarding_id) references public.shuttle_boardings(company_id, id) on delete restrict
);
create index shuttle_entitlements_subscription_idx on public.shuttle_entitlements (company_id, subscription_id);

create table public.shuttle_entitlement_events (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  entitlement_id uuid not null,
  kind text not null check (kind in ('granted', 'consumed', 'void', 'restored')),
  boarding_id uuid,
  reason text check (reason is null or length(reason) <= 60),
  actor_id uuid references public.profiles(id) on delete set null,
  at timestamptz not null default now(),
  constraint shuttle_entitlement_events_fk foreign key (company_id, entitlement_id) references public.shuttle_entitlements(company_id, id) on delete restrict
);
create index shuttle_entitlement_events_idx on public.shuttle_entitlement_events (company_id, entitlement_id, at);

create trigger "000_tenant_guard" before insert or update on public.shuttle_entitlements for each row execute function app_private.tenant_guard();
create trigger forbid_company_id_change before update on public.shuttle_entitlements for each row execute function app_private.forbid_company_id_change();
create trigger "000_tenant_guard" before insert or update on public.shuttle_entitlement_events for each row execute function app_private.tenant_guard();
create trigger forbid_modify_row before update or delete on public.shuttle_entitlement_events for each row execute function app_private.forbid_modify();
create trigger forbid_modify_stmt before truncate on public.shuttle_entitlement_events for each statement execute function app_private.forbid_modify();
do $$ declare t text; begin
  foreach t in array array['shuttle_entitlements', 'shuttle_entitlement_events'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy tenant_select on public.%I for select to authenticated using (app_private.has_permission(company_id, %L))', t, 'shuttle.read');
    execute format('create policy platform_select on public.%I for select to authenticated using (app_private.is_platform_user())', t);
  end loop;
end $$;

-- ======================= GRANT / VOID FOLLOW THE SUBSCRIPTION STATUS =======================
create function app_private.shuttle_entitlements_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status is not distinct from old.status then return new; end if;
  if not exists (select 1 from public.route_plans pl where pl.company_id = new.company_id and pl.id = new.plan_id and pl.model = 'shuttle_pair') then return new; end if;
  if new.status = 'active' then
    with ins as (
      insert into public.shuttle_entitlements (company_id, subscription_id, direction)
      select new.company_id, new.id, d from unnest(array['outbound', 'return']) d
      on conflict (subscription_id, direction) do nothing returning id, company_id)
    insert into public.shuttle_entitlement_events (company_id, entitlement_id, kind, actor_id) select company_id, id, 'granted', auth.uid() from ins;
  elsif new.status in ('expired', 'cancelled') then
    with v as (
      update public.shuttle_entitlements e set status = 'void', voided_at = now(), void_reason = new.status
       where e.subscription_id = new.id and e.status = 'available' returning e.id, e.company_id)
    insert into public.shuttle_entitlement_events (company_id, entitlement_id, kind, reason, actor_id) select company_id, id, 'void', new.status, auth.uid() from v;
  end if;
  return new;
end $$;
create trigger shuttle_entitlements_sync after update of status on public.route_subscriptions for each row execute function app_private.shuttle_entitlements_sync();

-- a manager voided a boarding (0084 writes an alighting of kind 'void'): give the ride back
create function app_private.shuttle_entitlement_restore() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind <> 'void' then return new; end if;
  with r as (
    update public.shuttle_entitlements e set status = 'available', consumed_by_boarding_id = null, consumed_at = null
     where e.consumed_by_boarding_id = new.boarding_id and e.status = 'consumed' returning e.id, e.company_id)
  insert into public.shuttle_entitlement_events (company_id, entitlement_id, kind, boarding_id, reason, actor_id) select company_id, id, 'restored', new.boarding_id, 'boarding_voided', auth.uid() from r;
  return new;
end $$;
create trigger shuttle_entitlement_restore after insert on public.shuttle_alightings for each row execute function app_private.shuttle_entitlement_restore();
revoke all on function app_private.shuttle_entitlements_sync(), app_private.shuttle_entitlement_restore() from public, anon, authenticated;

-- ======================= CREATE A SHUTTLE PASS PLAN =======================
create function public.shuttle_create_plan(p_service_id uuid, p_name text, p_price numeric, p_validity_type text, p_duration_months integer default null,
                                           p_starts_on date default null, p_ends_on date default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_company uuid; v_route uuid; v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select sv.company_id, sv.route_id into v_company, v_route from public.shuttle_services sv where sv.id = p_service_id and sv.is_active;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'service not found' using errcode = 'P0002'; end if;
  if not app_private.shuttle_enabled(v_company) then raise exception 'shuttle operations are not included in the plan' using errcode = '42501'; end if;
  insert into public.route_plans (company_id, route_id, name, price, validity_type, duration_months, starts_on, ends_on, created_by, model)
  values (v_company, v_route, btrim(p_name), p_price, p_validity_type, p_duration_months, p_starts_on, p_ends_on, auth.uid(), 'shuttle_pair') returning id into v_id;
  perform app_private.write_audit('company_user', v_company, 'route_plan.created', 'route_plan', v_id,
    jsonb_build_object('route_id', v_route, 'price', p_price, 'validity_type', p_validity_type, 'model', 'shuttle_pair'));
  return v_id;
end $$;

-- ======================= BOARD A PASS HOLDER BY MASAR =======================
create function public.shuttle_board_masar(p_session uuid, p_code text, p_to_pos integer, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_code text := btrim(coalesce(p_code, '')); v_company uuid; s public.shuttle_vehicle_sessions%rowtype; d public.shuttle_operating_days%rowtype;
  r public.shuttle_runs%rowtype; svc public.shuttle_services%rowtype; v_visit public.shuttle_station_visits%rowtype; v_ev record; v_fp text; v_ver jsonb; v_masar text;
  v_verified boolean := true; v_prof public.profiles%rowtype; sub public.route_subscriptions%rowtype; v_dir text; v_ent public.shuttle_entitlements%rowtype; v_cust uuid; v_bid uuid;
  v_tid uuid; v_boarding uuid; v_free integer; v_rows integer; v_out text; v_res jsonb; v_extra jsonb := '{}'::jsonb; v_n integer;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or p_to_pos is null then raise exception 'invalid input' using errcode = '22023'; end if;
  -- authorize BEFORE any lock: operate, or the driver of THIS session
  select ss.company_id into v_company from public.shuttle_vehicle_sessions ss where ss.id = p_session;
  if v_company is null or not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.board');
  s := app_private.shuttle_lock_session(p_session);                                           -- day (share) -> session
  if not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  v_fp := left(encode(sha256(convert_to(v_code || '|' || p_to_pos::text, 'UTF8')), 'hex'), 16);

  select e.kind, e.payload into v_ev from public.shuttle_events e where e.session_id = s.id and e.idempotency_key = v_key;
  if found then
    if v_ev.kind not in ('masar.boarded', 'masar.refused') or v_ev.payload ->> 'fp' is distinct from v_fp then
      raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    return (v_ev.payload -> 'result') || jsonb_build_object('replayed', true);
  end if;

  select * into d from public.shuttle_operating_days x where x.id = s.day_id;
  select * into r from public.shuttle_runs x where x.id = s.current_run_id;
  select * into svc from public.shuttle_services x where x.id = d.service_id;
  select * into v_visit from public.shuttle_station_visits v where v.session_id = s.id and v.run_id = r.id and v.station_idx = s.station_idx;
  v_n := jsonb_array_length(d.stations);
  if p_to_pos <= s.station_idx or p_to_pos > v_n - 1 then raise exception 'invalid destination' using errcode = '22023'; end if;

  -- 1. who is this? (same codes as shuttle_scan_identity)
  if left(v_code, 4) = 'MQ1.' then
    v_ver := app_private.verify_masar_qr(v_code);
    if v_ver ->> 'state' = 'invalid' then raise exception 'invalid code' using errcode = 'P0002'; end if;
    if v_ver ->> 'state' = 'expired' then v_out := 'qr_expired'; else v_masar := v_ver ->> 'masar_id'; end if;
  elsif upper(v_code) ~ '^MSR-[2-9A-HJ-NP-Z]{4}-[2-9A-HJ-NP-Z]{4}$' then
    v_verified := false; v_masar := upper(v_code);
  else
    raise exception 'invalid code' using errcode = 'P0002';
  end if;

  -- 2. the bus and the day
  if v_out is null then
    if d.status <> 'open' then v_out := 'day_closed';
    elsif s.state <> 'loading' then v_out := 'not_loading'; v_extra := jsonb_build_object('state', s.state);
    elsif v_visit.loading_closed_at is not null then v_out := 'loading_closed'; end if;
  end if;

  -- 3. the pass: an active shuttle pass of THIS service's route whose validity covers the operating day (not now())
  if v_out is null then
    select * into v_prof from public.profiles p where p.masar_id = v_masar and p.is_active;
    if not found then v_out := 'unknown_id';
    else
      select x.* into sub from public.route_subscriptions x join public.route_plans pl on pl.company_id = x.company_id and pl.id = x.plan_id
       where x.company_id = v_company and x.user_id = v_prof.id and x.status = 'active' and pl.model = 'shuttle_pair' and pl.route_id = svc.route_id
         and d.service_date between x.valid_from and x.valid_to order by x.valid_to desc, x.id limit 1;
      if not found then v_out := 'no_subscription'; end if;
    end if;
  end if;

  if v_out is null then
    perform 1 from public.shuttle_runs x where x.id = r.id for update;                        -- -> run
    v_dir := case when r.direction = svc.outbound_direction then 'outbound' else 'return' end;
    if exists (select 1 from public.shuttle_boardings bd join public.shuttle_bookings b on b.id = bd.booking_id
                where b.subscription_id = sub.id and bd.run_id = r.id and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = bd.id)) then
      v_out := 'already_boarded';
    else
      select * into v_ent from public.shuttle_entitlements e where e.subscription_id = sub.id and e.direction = v_dir and e.status = 'available' for update skip locked;   -- -> entitlement
      if not found then v_out := 'no_entitlement'; v_extra := jsonb_build_object('direction', v_dir); end if;
    end if;
  end if;

  if v_out is null then
    select min(g.capacity - g.confirmed_seats), count(*) into v_free, v_rows from public.shuttle_run_segments g
     where g.run_id = r.id and g.seg_idx >= s.station_idx and g.seg_idx < p_to_pos;
    if v_rows <> p_to_pos - s.station_idx then raise exception 'segment rows missing for run' using errcode = '55000'; end if;
    if v_free < 1 then v_out := 'no_capacity'; v_extra := jsonb_build_object('free_seats', v_free); end if;
  end if;

  if v_out is null then
    select c.id into v_cust from public.customers c where c.company_id = v_company and c.user_id = v_prof.id and c.deleted_at is null;
    if v_cust is null and not exists (select 1 from public.customers c where c.company_id = v_company and c.phone = sub.member_phone and c.deleted_at is null) then
      insert into public.customers (company_id, user_id, full_name, phone) values (v_company, v_prof.id, sub.member_name, sub.member_phone) returning id into v_cust;
    end if;
    insert into public.shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, status, source, decided_at, decided_by, subscription_id, payment_mode)
    values (v_company, s.day_id, r.id, v_cust, s.station_idx, p_to_pos, 1, 'confirmed', 'staff', now(), auth.uid(), sub.id, 'subscription') returning id into v_bid;
    perform app_private.shuttle_apply_segments(r.id, s.station_idx, p_to_pos, 1, 1);          -- the one writer; the ticket comes from the trigger
    select t.id into v_tid from public.shuttle_tickets t where t.booking_id = v_bid and t.status = 'valid';
    perform app_private.shuttle_board_one(v_tid, v_bid, s.id, v_visit.id, 'masar');
    select bd.id into v_boarding from public.shuttle_boardings bd where bd.ticket_id = v_tid;
    update public.shuttle_entitlements set status = 'consumed', consumed_by_boarding_id = v_boarding, consumed_at = now() where id = v_ent.id;
    insert into public.shuttle_entitlement_events (company_id, entitlement_id, kind, boarding_id, actor_id) values (v_company, v_ent.id, 'consumed', v_boarding, auth.uid());
    v_res := jsonb_build_object('outcome', 'boarded', 'booking_id', v_bid, 'boarding_id', v_boarding, 'direction', v_dir, 'verified', v_verified,
      'passenger', coalesce(sub.member_name, v_prof.full_name), 'masar_id', v_masar, 'from_name', app_private.shuttle_station_name(d.stations, r.direction, s.station_idx),
      'to_name', app_private.shuttle_station_name(d.stations, r.direction, p_to_pos), 'replayed', false);
    perform app_private.shuttle_log(s.company_id, s.day_id, s.id, 'masar.boarded', jsonb_build_object('outcome', 'boarded', 'fp', v_fp, 'result', v_res), null, v_key);
    perform app_private.write_audit('company_user', v_company, 'shuttle_boarding.pass_boarded', 'shuttle_boarding', v_boarding,
      jsonb_build_object('booking_id', v_bid, 'subscription_id', sub.id, 'direction', v_dir, 'verified', v_verified));
    return v_res;
  end if;

  -- a refusal carries no personal data; it is logged with the key so a retry replays
  v_res := jsonb_build_object('outcome', v_out, 'replayed', false) || v_extra;
  perform app_private.shuttle_log(s.company_id, s.day_id, s.id, 'masar.refused', jsonb_build_object('outcome', v_out, 'fp', v_fp, 'result', v_res), null, v_key);
  return v_res;
end $$;

revoke all on function public.shuttle_board_masar(uuid, text, integer, text), public.shuttle_create_plan(uuid, text, numeric, text, integer, date, date) from public, anon;
grant execute on function public.shuttle_board_masar(uuid, text, integer, text), public.shuttle_create_plan(uuid, text, numeric, text, integer, date, date) to authenticated;
