-- 0131: sales agents, phase 3. Booking requests with a 30-minute seat hold, company / MALAKY decision, expiry job.
-- WHAT: bookings.source gains 'agent'; platform_users.can_decide_agent_bookings (separate permission, set by a super admin);
--   tables agent_booking_requests + agent_booking_request_events (RLS select-only, append-only events);
--   RPCs agent_create_booking_request, agent_cancel_booking_request, company_decide_agent_booking, platform_decide_agent_booking,
--   admin_set_platform_approver; reads agent_my_booking_requests, company_agent_booking_requests, platform_agent_booking_queue;
--   app_private.expire_agent_booking_requests() scheduled every minute with pg_cron (when the extension exists).
-- RULES (decided by the owner): the agent creates booking (status pending, source agent) + request in ONE transaction; the pending booking holds the seats
--   (the existing seat counter counts every non-cancelled booking). hold_expires_at = created_at + 30 min. Approval restarts a fresh 30 minutes for payment.
--   The company decides with agents.write. MALAKY may decide only with can_decide_agent_bookings, only after the company has been silent for 10 minutes,
--   and always with a reason. The agent may cancel until a payment is recorded (payments arrive in phase 4: the cancel RPC will check them then).
--   Nobody can confirm an agent booking by hand: the bookings trigger refuses pending->confirmed for source 'agent' unless the confirm RPC (phase 4) sets app.agent_confirm.
--   A late approval never revives an expired request. Expiry cancels the booking once (the seat counter releases the seats once).
-- NOT HERE: payment, wallet, ticket issue, commission (phase 4); the screens (phase 5).
-- ROLLBACK: drop the three "000_tenant_guard" triggers; select cron.unschedule('expire-agent-booking-requests') if scheduled; drop the RPCs and app_private.expire_agent_booking_requests();
--   drop table public.agent_booking_request_events, public.agent_booking_requests; alter table platform_users drop column can_decide_agent_bookings;
--   restore bookings_before_write() from 0010 and the bookings_source_check ('web','staff'); agent-source bookings must first be deleted or set to 'staff'.
set search_path = public, extensions;

alter table public.bookings drop constraint bookings_source_check;
alter table public.bookings add constraint bookings_source_check check (source in ('web','staff','agent'));

alter table public.platform_users add column can_decide_agent_bookings boolean not null default false;

-- ---------- tables ----------
create table public.agent_booking_requests (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.agents(id) on delete restrict,
  branch_id uuid not null,
  agent_user_id uuid not null,
  company_id uuid not null,
  agreement_id uuid not null,
  trip_id uuid not null,
  booking_id uuid not null,
  status text not null default 'pending_approval' check (status in ('pending_approval','approved_awaiting_payment','confirmed','rejected','expired','cancelled')),
  hold_expires_at timestamptz not null,
  decided_by uuid references public.profiles(id) on delete set null,
  approver_type text check (approver_type in ('company','platform')),
  decided_at timestamptz,
  decision_reason text check (decision_reason is null or length(decision_reason) <= 500),
  idempotency_key text not null check (length(idempotency_key) between 8 and 128),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (agent_id, branch_id) references public.agent_branches(agent_id, id),
  foreign key (agent_id, agent_user_id) references public.agent_users(agent_id, id),
  foreign key (company_id, agreement_id) references public.agent_operator_agreements(company_id, id),
  foreign key (company_id, trip_id) references public.trips(company_id, id),
  foreign key (company_id, booking_id) references public.bookings(company_id, id),
  unique (booking_id),
  unique (agent_id, idempotency_key),
  check ((status in ('rejected') and decision_reason is not null) or status <> 'rejected')
);
-- the tenant guard (0008) on every table that carries a company_id; 0130 forgot its two tables, so they are added here
create trigger "000_tenant_guard" before insert or update on public.agent_booking_requests for each row execute function app_private.tenant_guard();
create trigger "000_tenant_guard" before insert or update on public.agent_operator_agreements for each row execute function app_private.tenant_guard();
create trigger "000_tenant_guard" before insert or update on public.agent_agreement_routes for each row execute function app_private.tenant_guard();
create index agent_booking_requests_company_idx on public.agent_booking_requests(company_id, status, created_at desc);
create index agent_booking_requests_agent_idx on public.agent_booking_requests(agent_id, created_at desc);
create index agent_booking_requests_expiry_idx on public.agent_booking_requests(hold_expires_at) where status in ('pending_approval','approved_awaiting_payment');

create table public.agent_booking_request_events (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.agent_booking_requests(id) on delete restrict,
  event_type text not null,
  old_status text,
  new_status text,
  actor_id uuid,
  actor_type text not null check (actor_type in ('agent','company','platform','system')),
  reason text,
  created_at timestamptz not null default now()
);
create index agent_booking_request_events_idx on public.agent_booking_request_events(request_id, created_at);

alter table public.agent_booking_requests enable row level security;
alter table public.agent_booking_request_events enable row level security;
grant select on public.agent_booking_requests, public.agent_booking_request_events to authenticated;
create policy agent_select on public.agent_booking_requests for select to authenticated
  using (app_private.has_agent_permission(agent_id, 'agent.bookings.read') and app_private.agent_branch_ok(agent_id, branch_id));
create policy company_select on public.agent_booking_requests for select to authenticated using (app_private.has_permission(company_id, 'agents.read'));
create policy platform_select on public.agent_booking_requests for select to authenticated using (app_private.is_platform_user());
create policy via_request on public.agent_booking_request_events for select to authenticated
  using (exists (select 1 from public.agent_booking_requests r where r.id = request_id));   -- RLS of the request decides

create function app_private.agent_request_event(p_request uuid, p_type text, p_old text, p_new text, p_actor_type text, p_reason text) returns void
language sql security definer set search_path = '' as $$
  insert into public.agent_booking_request_events (request_id, event_type, old_status, new_status, actor_id, actor_type, reason)
  values (p_request, p_type, p_old, p_new, auth.uid(), p_actor_type, nullif(trim(coalesce(p_reason, '')), ''))
$$;
revoke all on function app_private.agent_request_event(uuid, text, text, text, text, text) from public, anon, authenticated;

-- ---------- bookings trigger: copy of the live 0010 definition + two additions for source 'agent' ----------
create or replace function app_private.bookings_before_write() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_trip_status text; v_rq uuid;
begin
  if tg_op = 'DELETE' then
    raise exception 'bookings are never deleted: cancel instead' using errcode = '23514';
  end if;

  if tg_op = 'INSERT' then
    select status into v_trip_status from public.trips where id = new.trip_id and company_id = new.company_id;
    if v_trip_status is distinct from 'scheduled' then
      raise exception 'trip is not open for booking' using errcode = '23514';
    end if;
    return new;
  end if;

  if new.trip_id is distinct from old.trip_id or new.customer_id is distinct from old.customer_id
     or new.seats_count is distinct from old.seats_count or new.unit_price is distinct from old.unit_price
     or new.total_amount is distinct from old.total_amount or new.currency is distinct from old.currency
     or new.reference is distinct from old.reference or new.source is distinct from old.source
     or new.pickup_stop_id is distinct from old.pickup_stop_id or new.dropoff_stop_id is distinct from old.dropoff_stop_id
  then
    raise exception 'booking fields are immutable after creation' using errcode = '23514';
  end if;

  if new.status is distinct from old.status then
    if not ( (old.status = 'pending'   and new.status in ('confirmed', 'cancelled', 'no_show'))
          or (old.status = 'confirmed' and new.status in ('completed', 'no_show', 'cancelled')) ) then
      raise exception 'invalid booking status transition: % -> %', old.status, new.status using errcode = '23514';
    end if;
    -- agent bookings are confirmed only by the agent confirm RPC (payment rules), never by hand
    if new.source = 'agent' and old.status = 'pending' and new.status = 'confirmed' and coalesce(current_setting('app.agent_confirm', true), '') <> 'on' then
      raise exception 'an agent booking is confirmed through its payment flow' using errcode = '23514';
    end if;
    if new.status = 'cancelled' then
      new.cancelled_at := coalesce(new.cancelled_at, now());
      new.cancelled_by := coalesce(new.cancelled_by, auth.uid());
      -- a company cancelling an agent booking by hand closes its open request too (own flows close the request first, so this finds nothing)
      if new.source = 'agent' then
        update public.agent_booking_requests r set status = 'cancelled', updated_at = now()
         where r.booking_id = new.id and r.status in ('pending_approval','approved_awaiting_payment') returning r.id into v_rq;
        if found then perform app_private.agent_request_event(v_rq, 'cancelled', 'open', 'cancelled', 'company', 'booking cancelled by the company'); end if;
      end if;
    end if;
  end if;
  return new;
end $$;

-- ---------- platform approver ----------
create function public.admin_set_platform_approver(p_user uuid, p_allowed boolean) returns void language plpgsql security definer set search_path = '' as $$
declare v_old boolean;
begin
  perform app_private.assert_platform(array['super_admin']);
  select can_decide_agent_bookings into v_old from public.platform_users where user_id = p_user and is_active for update;
  if not found then raise exception 'platform user not found' using errcode = 'P0002'; end if;
  update public.platform_users set can_decide_agent_bookings = coalesce(p_allowed, false), updated_at = now() where user_id = p_user;
  perform app_private.audit_platform(null, 'agent.approver_changed', 'platform_user', p_user, jsonb_build_object('allowed', v_old), jsonb_build_object('allowed', coalesce(p_allowed, false)));
end $$;
create function app_private.is_agent_booking_approver() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.platform_users where user_id = auth.uid() and is_active and can_decide_agent_bookings)
$$;
revoke all on function public.admin_set_platform_approver(uuid, boolean) from public, anon;
grant execute on function public.admin_set_platform_approver(uuid, boolean) to authenticated;
revoke all on function app_private.is_agent_booking_approver() from public, anon, authenticated;

-- ---------- expiry (one place, used by the job and by a late decision) ----------
create function app_private.expire_agent_request(p_request uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype;
begin
  select * into r from public.agent_booking_requests where id = p_request for update;      -- caller already holds the trip lock when it matters
  if not found or r.status not in ('pending_approval','approved_awaiting_payment') or r.hold_expires_at > now() then return false; end if;
  update public.agent_booking_requests set status = 'expired', updated_at = now() where id = r.id;   -- request first: the bookings trigger then finds nothing open
  update public.bookings set status = 'cancelled', cancellation_reason = 'agent request expired' where id = r.booking_id and status = 'pending';   -- seats released once, by the counter
  perform app_private.agent_request_event(r.id, 'expired', r.status, 'expired', 'system', 'hold ended');
  perform app_private.write_audit('system', r.company_id, 'agent.booking_expired', 'agent_booking_request', r.id, jsonb_build_object('booking_id', r.booking_id, 'was', r.status));
  -- phase 4: release a reserved prepaid amount here, once
  return true;
end $$;
create function app_private.expire_agent_booking_requests() returns integer language plpgsql security definer set search_path = '' as $$
declare r record; n integer := 0;
begin
  for r in select id, trip_id, company_id from public.agent_booking_requests
            where status in ('pending_approval','approved_awaiting_payment') and hold_expires_at <= now() order by hold_expires_at limit 500 loop
    perform 1 from public.trips t where t.id = r.trip_id and t.company_id = r.company_id for update;     -- trip first, like every booking path
    if app_private.expire_agent_request(r.id) then n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke all on function app_private.expire_agent_request(uuid), app_private.expire_agent_booking_requests() from public, anon, authenticated;

do $cron$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.unschedule(jobid) from cron.job where jobname = 'expire-agent-booking-requests';
    perform cron.schedule('expire-agent-booking-requests', '* * * * *', 'select app_private.expire_agent_booking_requests()');
  else
    raise notice 'pg_cron is not available: enable it, then run: select cron.schedule(''expire-agent-booking-requests'', ''* * * * *'', ''select app_private.expire_agent_booking_requests()'')';
  end if;
end $cron$;

-- ---------- agent: create ----------
create function public.agent_create_booking_request(p_agent uuid, p_branch uuid, p_trip uuid, p_customer_name text, p_customer_phone text, p_seats integer,
  p_idempotency_key text, p_pickup_stop_id uuid default null, p_dropoff_stop_id uuid default null, p_bags integer default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid(); v_au uuid; v_company uuid; v_trip public.trips%rowtype; v_set public.company_settings%rowtype; v_agr uuid;
  v_name text := trim(coalesce(p_customer_name, '')); v_phone text := app_private.normalize_phone(p_customer_phone);
  v_key text := nullif(trim(coalesce(p_idempotency_key, '')), ''); v_bags integer := coalesce(p_bags, 0);
  v_req public.agent_booking_requests%rowtype; v_cust uuid; v_bid uuid; v_ref text; v_attempt int := 0; v_rid uuid;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.bookings.create') or not app_private.agent_branch_ok(p_agent, p_branch)
     or not exists (select 1 from public.agent_branches b where b.id = p_branch and b.agent_id = p_agent and b.status = 'active') then
    raise exception 'agent not found' using errcode = 'P0002'; end if;
  select au.id into v_au from public.agent_users au where au.agent_id = p_agent and au.user_id = v_uid and au.status = 'active';

  if length(v_name) < 1 or length(v_name) > 120 then raise exception 'invalid customer name' using errcode = '22023'; end if;
  if v_phone is null then raise exception 'invalid phone number: must be international format (E.164)' using errcode = '22023'; end if;
  if p_seats is null or p_seats < 1 then raise exception 'invalid seats' using errcode = '22023'; end if;
  if v_bags < 0 or v_bags > 50 then raise exception 'invalid bags' using errcode = '22023'; end if;
  if v_key is null or length(v_key) < 8 or length(v_key) > 128 then raise exception 'invalid idempotency key' using errcode = '22023'; end if;

  select t.company_id into v_company from public.trips t where t.id = p_trip;
  if v_company is null then raise exception 'trip not found' using errcode = 'P0002'; end if;

  -- retry of a finished request: same agent, same key, same content
  select * into v_req from public.agent_booking_requests r where r.agent_id = p_agent and r.idempotency_key = v_key;
  if found then
    if v_req.trip_id <> p_trip or not exists (select 1 from public.bookings b join public.customers c on c.id = b.customer_id
         where b.id = v_req.booking_id and b.seats_count = p_seats and b.bags_count = v_bags and c.phone = v_phone) then
      raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
    return jsonb_build_object('request_id', v_req.id, 'booking_id', v_req.booking_id, 'status', v_req.status, 'hold_expires_at', v_req.hold_expires_at, 'idempotent_replay', true);
  end if;

  select * into v_trip from public.trips t where t.id = p_trip and t.company_id = v_company for update;      -- serialises everyone on this trip's seats
  select * into v_req from public.agent_booking_requests r where r.agent_id = p_agent and r.idempotency_key = v_key;   -- may have committed while we waited
  if found then
    if v_req.trip_id <> p_trip then raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
    return jsonb_build_object('request_id', v_req.id, 'booking_id', v_req.booking_id, 'status', v_req.status, 'hold_expires_at', v_req.hold_expires_at, 'idempotent_replay', true);
  end if;

  select a.id into v_agr from public.agent_operator_agreements a where a.agent_id = p_agent and a.company_id = v_company and a.status = 'active';
  if v_agr is null or not app_private.agreement_allows_sale(p_agent, v_company, v_trip.route_id) then
    raise exception 'no active agreement for this route' using errcode = '23514'; end if;

  select * into v_set from public.company_settings s where s.company_id = v_company;
  if v_trip.status <> 'scheduled' then raise exception 'trip is not open for booking' using errcode = '23514'; end if;
  if v_trip.departure_at <= now() then raise exception 'trip already departed' using errcode = '23514'; end if;
  if p_seats > v_set.max_seats_per_booking then raise exception 'seats per booking exceeded' using errcode = '23514'; end if;
  if v_trip.capacity - v_trip.seats_booked < p_seats then
    raise exception 'not enough seats available' using errcode = '23514', hint = format('available=%s', v_trip.capacity - v_trip.seats_booked); end if;
  if p_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_pickup_stop_id
       and s.company_id = v_company and s.route_id = v_trip.route_id and s.is_active and s.stop_type in ('pickup','both')) then
    raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_dropoff_stop_id
       and s.company_id = v_company and s.route_id = v_trip.route_id and s.is_active and s.stop_type in ('dropoff','both')) then
    raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;

  -- customer: find or create by (company, phone); an existing name is never overwritten
  insert into public.customers (company_id, full_name, phone) values (v_company, v_name, v_phone)
  on conflict (company_id, phone) where deleted_at is null do nothing returning id into v_cust;
  if v_cust is null then select c.id into v_cust from public.customers c where c.company_id = v_company and c.phone = v_phone and c.deleted_at is null; end if;

  loop
    v_attempt := v_attempt + 1;
    v_ref := app_private.new_booking_reference();
    begin
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count,
                                   unit_price, total_amount, currency, status, payment_status, source, created_by, bags_count)
      values (v_company, v_ref, p_trip, v_cust, p_pickup_stop_id, p_dropoff_stop_id, p_seats,
              v_trip.price, v_trip.price * p_seats, v_set.currency, 'pending', 'unpaid', 'agent', v_uid, v_bags)
      returning id into v_bid;
      exit;
    exception when unique_violation then
      if v_attempt >= 8 then raise; end if;      -- reference collision: try another code
    end;
  end loop;

  insert into public.agent_booking_requests (agent_id, branch_id, agent_user_id, company_id, agreement_id, trip_id, booking_id, hold_expires_at, idempotency_key)
  values (p_agent, p_branch, v_au, v_company, v_agr, p_trip, v_bid, now() + interval '30 minutes', v_key) returning id into v_rid;
  perform app_private.agent_request_event(v_rid, 'created', null, 'pending_approval', 'agent', null);
  perform app_private.write_audit('agent_user', v_company, 'agent.booking_requested', 'agent_booking_request', v_rid,
    jsonb_build_object('agent_id', p_agent, 'trip_id', p_trip, 'seats', p_seats, 'bags', v_bags, 'reference', v_ref));
  return jsonb_build_object('request_id', v_rid, 'booking_id', v_bid, 'reference', v_ref, 'status', 'pending_approval',
    'hold_expires_at', now() + interval '30 minutes', 'total_amount', v_trip.price * p_seats, 'currency', v_set.currency, 'idempotent_replay', false);
end $$;

-- ---------- agent: cancel (until a payment exists) ----------
create function public.agent_cancel_booking_request(p_request uuid, p_reason text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; v_trip uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select trip_id into v_trip from public.agent_booking_requests where id = p_request;
  if v_trip is null then raise exception 'request not found' using errcode = 'P0002'; end if;
  perform 1 from public.trips t where t.id = v_trip for update;                                  -- trip first
  select * into r from public.agent_booking_requests where id = p_request for update;
  if not app_private.has_agent_permission(r.agent_id, 'agent.bookings.cancel') or not app_private.agent_branch_ok(r.agent_id, r.branch_id) then
    raise exception 'request not found' using errcode = 'P0002'; end if;
  if length(coalesce(p_reason, '')) > 500 then raise exception 'input too long' using errcode = '22023'; end if;
  if r.status = 'cancelled' then return jsonb_build_object('request_id', r.id, 'status', 'cancelled', 'already_cancelled', true); end if;
  if r.status not in ('pending_approval','approved_awaiting_payment') then raise exception 'request can no longer be cancelled' using errcode = '23514'; end if;
  -- phase 4: refuse here once a payment record or a wallet capture exists, and release a wallet reservation once
  update public.agent_booking_requests set status = 'cancelled', decision_reason = coalesce(nullif(trim(coalesce(p_reason, '')), ''), decision_reason), updated_at = now() where id = r.id;
  update public.bookings set status = 'cancelled', cancellation_reason = coalesce(nullif(trim(coalesce(p_reason, '')), ''), 'cancelled by the agent') where id = r.booking_id and status = 'pending';
  perform app_private.agent_request_event(r.id, 'cancelled', r.status, 'cancelled', 'agent', p_reason);
  perform app_private.write_audit('agent_user', r.company_id, 'agent.booking_cancelled', 'agent_booking_request', r.id, jsonb_build_object('was', r.status));
  return jsonb_build_object('request_id', r.id, 'status', 'cancelled', 'already_cancelled', false);
end $$;

-- ---------- decisions: one internal function, two public doors ----------
create function app_private.decide_agent_booking(p_request uuid, p_approve boolean, p_reason text, p_type text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; v_trip public.trips%rowtype; v_reason text := nullif(trim(coalesce(p_reason, '')), ''); v_new text := case when p_approve then 'approved_awaiting_payment' else 'rejected' end;
begin
  if length(coalesce(p_reason, '')) > 500 then raise exception 'input too long' using errcode = '22023'; end if;
  if (not p_approve or p_type = 'platform') and v_reason is null then raise exception 'a reason is required' using errcode = '22023'; end if;
  select trip_id, company_id into r.trip_id, r.company_id from public.agent_booking_requests where id = p_request;
  if r.trip_id is null then raise exception 'request not found' using errcode = 'P0002'; end if;
  select * into v_trip from public.trips t where t.id = r.trip_id and t.company_id = r.company_id for update;      -- trip first
  select * into r from public.agent_booking_requests where id = p_request for update;

  if r.status = v_new then return jsonb_build_object('request_id', r.id, 'status', r.status, 'already_decided', true); end if;
  if r.hold_expires_at <= now() and r.status in ('pending_approval','approved_awaiting_payment') then
    perform app_private.expire_agent_request(r.id);
    return jsonb_build_object('request_id', r.id, 'status', 'expired', 'already_decided', false);       -- a late answer never revives a request
  end if;
  if r.status <> 'pending_approval' then raise exception 'request is not waiting for a decision' using errcode = '23514'; end if;
  if p_type = 'platform' and r.created_at + interval '10 minutes' > now() then
    raise exception 'the company still has time to answer' using errcode = '23514'; end if;

  if p_approve then
    if not exists (select 1 from public.agent_operator_agreements a where a.id = r.agreement_id and a.status = 'active')
       or not app_private.agreement_allows_sale(r.agent_id, r.company_id, v_trip.route_id) then
      raise exception 'the agreement does not allow this sale any more' using errcode = '23514'; end if;
    if v_trip.status <> 'scheduled' or v_trip.departure_at <= now() then raise exception 'trip is not open for booking' using errcode = '23514'; end if;
    update public.agent_booking_requests set status = v_new, hold_expires_at = now() + interval '30 minutes', decided_by = auth.uid(), approver_type = p_type,
           decided_at = now(), decision_reason = v_reason, updated_at = now() where id = r.id;
  else
    update public.agent_booking_requests set status = v_new, decided_by = auth.uid(), approver_type = p_type, decided_at = now(), decision_reason = v_reason, updated_at = now() where id = r.id;
    update public.bookings set status = 'cancelled', cancellation_reason = 'agent request rejected' where id = r.booking_id and status = 'pending';
  end if;
  perform app_private.agent_request_event(r.id, case when p_approve then 'approved' else 'rejected' end, r.status, v_new, p_type, v_reason);
  perform app_private.write_audit(case when p_type = 'platform' then 'platform_user' else 'company_user' end, r.company_id,
    case when p_approve then 'agent.booking_approved' else 'agent.booking_rejected' end, 'agent_booking_request', r.id,
    jsonb_build_object('approver_type', p_type, 'reason', v_reason));
  return jsonb_build_object('request_id', r.id, 'status', v_new, 'already_decided', false);
end $$;
revoke all on function app_private.decide_agent_booking(uuid, boolean, text, text) from public, anon, authenticated;

create function public.company_decide_agent_booking(p_request uuid, p_approve boolean, p_reason text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_company uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select company_id into v_company from public.agent_booking_requests where id = p_request;
  if v_company is null or not app_private.has_permission(v_company, 'agents.write') or not app_private.is_company_active(v_company) then
    raise exception 'request not found' using errcode = 'P0002'; end if;
  return app_private.decide_agent_booking(p_request, p_approve, p_reason, 'company');
end $$;
create function public.platform_decide_agent_booking(p_request uuid, p_approve boolean, p_reason text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.is_agent_booking_approver() then raise exception 'forbidden' using errcode = '42501'; end if;
  return app_private.decide_agent_booking(p_request, p_approve, p_reason, 'platform');
end $$;

-- ---------- reads ----------
create function public.agent_my_booking_requests(p_agent uuid) returns table (id uuid, reference text, status text, hold_expires_at timestamptz, company_name text, route_name text,
  departure_at timestamptz, customer_name text, customer_phone text, seats int, bags int, total_amount numeric, currency text, decision_reason text, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.bookings.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select r.id, b.reference::text, r.status, r.hold_expires_at, co.name::text, ro.name::text, t.departure_at, cu.full_name::text, cu.phone::text, b.seats_count::int, b.bags_count::int, b.total_amount, b.currency::text, r.decision_reason, r.created_at
    from public.agent_booking_requests r join public.bookings b on b.id = r.booking_id join public.customers cu on cu.id = b.customer_id
    join public.trips t on t.id = r.trip_id join public.routes ro on ro.id = t.route_id join public.companies co on co.id = r.company_id
   where r.agent_id = p_agent and app_private.agent_branch_ok(r.agent_id, r.branch_id) order by r.created_at desc limit 200;
end $$;
create function public.company_agent_booking_requests() returns table (id uuid, reference text, status text, hold_expires_at timestamptz, agent_name text, branch_name text, route_name text,
  departure_at timestamptz, customer_name text, customer_phone text, seats int, bags int, total_amount numeric, currency text, decision_reason text, approver_type text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, b.reference::text, r.status, r.hold_expires_at, g.name::text, br.name::text, ro.name::text, t.departure_at, cu.full_name::text, cu.phone::text, b.seats_count::int, b.bags_count::int, b.total_amount, b.currency::text, r.decision_reason, r.approver_type, r.created_at
    from public.agent_booking_requests r join public.bookings b on b.id = r.booking_id join public.customers cu on cu.id = b.customer_id
    join public.trips t on t.id = r.trip_id join public.routes ro on ro.id = t.route_id join public.agents g on g.id = r.agent_id join public.agent_branches br on br.id = r.branch_id
   where r.company_id in (select c from app_private.current_company_ids() c) and app_private.has_permission(r.company_id, 'agents.read')
   order by r.created_at desc limit 200
$$;
create function public.platform_agent_booking_queue() returns table (id uuid, company_name text, agent_name text, route_name text, departure_at timestamptz, seats int, status text, hold_expires_at timestamptz, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not app_private.is_agent_booking_approver() then raise exception 'forbidden' using errcode = '42501'; end if;
  return query select r.id, co.name::text, g.name::text, ro.name::text, t.departure_at, b.seats_count::int, r.status, r.hold_expires_at, r.created_at
    from public.agent_booking_requests r join public.bookings b on b.id = r.booking_id join public.trips t on t.id = r.trip_id join public.routes ro on ro.id = t.route_id
    join public.companies co on co.id = r.company_id join public.agents g on g.id = r.agent_id
   where r.status = 'pending_approval' and r.created_at + interval '10 minutes' <= now() and r.hold_expires_at > now() order by r.created_at limit 200;
end $$;

revoke all on function public.agent_create_booking_request(uuid, uuid, uuid, text, text, integer, text, uuid, uuid, integer),
  public.agent_cancel_booking_request(uuid, text), public.company_decide_agent_booking(uuid, boolean, text), public.platform_decide_agent_booking(uuid, boolean, text),
  public.agent_my_booking_requests(uuid), public.company_agent_booking_requests(), public.platform_agent_booking_queue() from public, anon;
grant execute on function public.agent_create_booking_request(uuid, uuid, uuid, text, text, integer, text, uuid, uuid, integer),
  public.agent_cancel_booking_request(uuid, text), public.company_decide_agent_booking(uuid, boolean, text), public.platform_decide_agent_booking(uuid, boolean, text),
  public.agent_my_booking_requests(uuid), public.company_agent_booking_requests(), public.platform_agent_booking_queue() to authenticated;
