-- 0132: sales agents, phase 4a. Money: prepaid wallet ledger, cash collection, confirmation, commission snapshot.
-- WHAT: tables agent_wallet_accounts, agent_wallet_transactions (append-only ledger), agent_payment_records, agent_commission_entries (RLS select-only,
--   tenant guard); agent_booking_requests.collection_mode ('cash'|'prepaid', chosen by the agent when selling);
--   RPCs admin_wallet_topup (super admin, MALAKY confirms the money arrived), agent_record_cash_collection, agent_my_wallets, company_agent_wallets;
--   agent_create_booking_request gains p_collection_mode (old signature dropped) and RESERVES the wallet amount for prepaid at creation;
--   app_private.agent_confirm: the ONE place an agent booking becomes confirmed (tickets issue through the existing bookings trigger),
--   prepaid confirms on approval, cash confirms when agent staff record the collection; the commission is snapshotted there.
-- RULES (decided by the owner): prepaid amount reserved at request creation, released on reject / expiry / cancel, captured at confirmation;
--   a wallet top-up money is held by the COMPANY (MALAKY only records it after checking receipt); cash confirms the booking when recorded;
--   commission = round(gross_total * agreement rate at confirmation, 2), gross_total = bookings.total_amount (bags are not priced on bookings, so no bag fee exists to add yet);
--   no negative balance; every movement has a unique reference and an idempotency key; ledger rows are never updated or deleted.
-- A confirmed agent booking cancelled by the company or by a trip cancellation is credited back in full: request cancelled, commission voided,
--   prepaid credited to the wallet (refund row), cash marked refund_due for the settlement. Agent-initiated refunds with policy are phase 4c.
-- NOT HERE: settlements and statements (4b), refund requests with policy (4c), agent screens (phase 5), ticket display for agents (phase 5).
-- ROLLBACK: restore the 0131 versions of the replaced functions (agent_create_booking_request with its 10-argument signature, decide_agent_booking,
--   expire_agent_request, agent_cancel_booking_request, bookings_before_write, agent_my_booking_requests, company_agent_booking_requests);
--   drop the new RPCs and tables; alter table agent_booking_requests drop column collection_mode. Only safe while no wallet or payment row exists.
set search_path = public, extensions;

alter table public.agent_booking_requests add column collection_mode text not null default 'cash' check (collection_mode in ('cash','prepaid'));

create table public.agent_wallet_accounts (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.agents(id) on delete restrict,
  company_id uuid not null references public.companies(id) on delete restrict,
  currency text not null default 'EGP' check (currency = 'EGP'),
  available_balance numeric(12,2) not null default 0 check (available_balance >= 0),
  reserved_balance numeric(12,2) not null default 0 check (reserved_balance >= 0),
  status text not null default 'active' check (status in ('active','frozen')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (agent_id, company_id, currency),
  unique (company_id, id)
);
create table public.agent_wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null,
  company_id uuid not null,
  request_id uuid references public.agent_booking_requests(id) on delete restrict,
  transaction_type text not null check (transaction_type in ('topup','reserve','capture','release','refund','adjustment')),
  amount numeric(12,2) not null check (amount > 0),
  reference text not null check (length(reference) between 3 and 120),
  idempotency_key text not null check (length(idempotency_key) between 3 and 160),
  created_by uuid,
  created_at timestamptz not null default now(),
  foreign key (company_id, wallet_id) references public.agent_wallet_accounts(company_id, id),
  unique (wallet_id, idempotency_key),
  unique (wallet_id, reference)
);
create index agent_wallet_transactions_request_idx on public.agent_wallet_transactions(request_id);
create table public.agent_payment_records (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.agent_booking_requests(id) on delete restrict,
  agent_id uuid not null references public.agents(id) on delete restrict,
  company_id uuid not null references public.companies(id) on delete restrict,
  collection_mode text not null check (collection_mode in ('cash','prepaid')),
  amount numeric(12,2) not null check (amount > 0),
  currency text not null,
  status text not null default 'collected' check (status in ('collected','refund_due','refunded')),
  collected_by uuid,
  collected_at timestamptz not null default now(),
  reference text,
  created_at timestamptz not null default now()
);
create table public.agent_commission_entries (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.agent_booking_requests(id) on delete restrict,
  booking_id uuid not null,
  agent_id uuid not null references public.agents(id) on delete restrict,
  company_id uuid not null references public.companies(id) on delete restrict,
  commission_rate numeric(5,4) not null check (commission_rate between 0 and 1),
  gross_total numeric(12,2) not null check (gross_total > 0),
  commission_amount numeric(12,2) not null check (commission_amount >= 0),
  currency text not null,
  status text not null default 'earned' check (status in ('earned','voided')),
  created_at timestamptz not null default now(),
  foreign key (company_id, booking_id) references public.bookings(company_id, id)
);
create index agent_payment_records_agent_idx on public.agent_payment_records(agent_id, collected_at desc);
create index agent_commission_entries_agent_idx on public.agent_commission_entries(agent_id, created_at desc);

do $g$ declare t text; begin
  foreach t in array array['agent_wallet_accounts','agent_wallet_transactions','agent_payment_records','agent_commission_entries'] loop
    execute format('create trigger "000_tenant_guard" before insert or update on public.%I for each row execute function app_private.tenant_guard()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy company_select on public.%I for select to authenticated using (app_private.has_permission(company_id, ''agents.read''))', t);
    execute format('create policy platform_select on public.%I for select to authenticated using (app_private.is_platform_user())', t);
  end loop;
end $g$;
create policy agent_select on public.agent_wallet_accounts for select to authenticated using (app_private.has_agent_permission(agent_id, 'agent.wallet.read'));
create policy agent_select on public.agent_wallet_transactions for select to authenticated
  using (exists (select 1 from public.agent_wallet_accounts w where w.id = wallet_id and app_private.has_agent_permission(w.agent_id, 'agent.wallet.read')));
create policy agent_select on public.agent_payment_records for select to authenticated using (app_private.has_agent_permission(agent_id, 'agent.reports.read'));
create policy agent_select on public.agent_commission_entries for select to authenticated using (app_private.has_agent_permission(agent_id, 'agent.reports.read'));

-- the ledger is final: not even the definer functions may change or remove a row
create function app_private.ledger_is_final() returns trigger language plpgsql set search_path = '' as $$
begin raise exception 'wallet ledger rows are final: correct with a reversing entry' using errcode = '23514'; end $$;
create trigger ledger_final before update or delete on public.agent_wallet_transactions for each row execute function app_private.ledger_is_final();

-- ---------- wallet helpers (callers hold the trip lock; each locks the wallet row) ----------
create function app_private.wallet_open_amount(p_request uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(case transaction_type when 'reserve' then amount when 'capture' then -amount when 'release' then -amount end), 0)
    from public.agent_wallet_transactions where request_id = p_request and transaction_type in ('reserve','capture','release')
$$;
create function app_private.wallet_move(p_request uuid, p_type text) returns void language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; w public.agent_wallet_accounts%rowtype; v_amt numeric; v_total numeric; v_key text := p_type || ':' || p_request;
begin
  select * into r from public.agent_booking_requests where id = p_request;
  select * into w from public.agent_wallet_accounts where agent_id = r.agent_id and company_id = r.company_id and currency = 'EGP' for update;
  if p_type = 'reserve' then
    select b.total_amount into v_amt from public.bookings b where b.id = r.booking_id;
    if not found or w.id is null or w.status <> 'active' or w.available_balance < v_amt then raise exception 'not enough wallet balance' using errcode = '23514'; end if;
    update public.agent_wallet_accounts set available_balance = available_balance - v_amt, reserved_balance = reserved_balance + v_amt, updated_at = now() where id = w.id;
  elsif p_type in ('release','capture') then
    v_amt := app_private.wallet_open_amount(p_request);
    if v_amt <= 0 then return; end if;                                                 -- nothing reserved (cash request) or already moved: no-op, once
    update public.agent_wallet_accounts set reserved_balance = reserved_balance - v_amt,
           available_balance = available_balance + case when p_type = 'release' then v_amt else 0 end, updated_at = now() where id = w.id;
  else  -- refund: give back what was captured and not yet refunded
    select coalesce(sum(case transaction_type when 'capture' then amount when 'refund' then -amount end), 0) into v_amt
      from public.agent_wallet_transactions where request_id = p_request and transaction_type in ('capture','refund');
    if v_amt <= 0 then return; end if;
    update public.agent_wallet_accounts set available_balance = available_balance + v_amt, updated_at = now() where id = w.id;
  end if;
  insert into public.agent_wallet_transactions (wallet_id, company_id, request_id, transaction_type, amount, reference, idempotency_key, created_by)
  values (w.id, w.company_id, p_request, p_type, v_amt, 'REQ:' || p_request || ':' || p_type, v_key, auth.uid());
end $$;
revoke all on function app_private.wallet_open_amount(uuid), app_private.wallet_move(uuid, text), app_private.ledger_is_final() from public, anon, authenticated;

-- ---------- the one place an agent booking becomes confirmed ----------
create function app_private.agent_confirm(p_request uuid, p_reference text) returns void language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; b public.bookings%rowtype; v_trip public.trips%rowtype; v_rate numeric; v_comm numeric;
begin
  select * into r from public.agent_booking_requests where id = p_request for update;
  if r.status = 'confirmed' then return; end if;
  if r.status <> 'approved_awaiting_payment' or r.hold_expires_at <= now() then raise exception 'request is not ready to be confirmed' using errcode = '23514'; end if;
  select * into v_trip from public.trips where id = r.trip_id and company_id = r.company_id;
  if v_trip.status <> 'scheduled' or v_trip.departure_at <= now() then raise exception 'trip is not open for booking' using errcode = '23514'; end if;
  select a.commission_rate into v_rate from public.agent_operator_agreements a where a.id = r.agreement_id and a.status = 'active';
  if v_rate is null or not app_private.agreement_allows_sale(r.agent_id, r.company_id, v_trip.route_id) then
    raise exception 'the agreement does not allow this sale any more' using errcode = '23514'; end if;
  select * into b from public.bookings where id = r.booking_id for update;
  if b.status <> 'pending' then raise exception 'booking is not pending' using errcode = '23514'; end if;

  perform set_config('app.agent_confirm', 'on', true);
  update public.bookings set status = 'confirmed', payment_status = 'paid' where id = b.id;      -- tickets are issued by the existing bookings trigger
  perform set_config('app.agent_confirm', 'off', true);

  if r.collection_mode = 'prepaid' then perform app_private.wallet_move(r.id, 'capture'); end if;
  insert into public.agent_payment_records (request_id, agent_id, company_id, collection_mode, amount, currency, collected_by, reference)
  values (r.id, r.agent_id, r.company_id, r.collection_mode, b.total_amount, b.currency, auth.uid(), nullif(trim(coalesce(p_reference, '')), ''));
  v_comm := round(b.total_amount * v_rate, 2);
  insert into public.agent_commission_entries (request_id, booking_id, agent_id, company_id, commission_rate, gross_total, commission_amount, currency)
  values (r.id, b.id, r.agent_id, r.company_id, v_rate, b.total_amount, v_comm, b.currency);
  update public.agent_booking_requests set status = 'confirmed', updated_at = now() where id = r.id;
  perform app_private.agent_request_event(r.id, 'confirmed', r.status, 'confirmed', case when r.collection_mode = 'prepaid' then 'system' else 'agent' end, null);
  perform app_private.write_audit(case when r.collection_mode = 'prepaid' then 'company_user' else 'agent_user' end, r.company_id, 'agent.booking_confirmed', 'agent_booking_request', r.id,
    jsonb_build_object('mode', r.collection_mode, 'gross', b.total_amount, 'rate', v_rate, 'commission', v_comm));
end $$;
revoke all on function app_private.agent_confirm(uuid, text) from public, anon, authenticated;

-- a confirmed agent booking cancelled by the company or by a trip cancellation: full credit, commission voided
create function app_private.agent_cancelled_after_confirm(p_booking uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype;
begin
  select * into r from public.agent_booking_requests where booking_id = p_booking and status = 'confirmed' for update;
  if not found then return; end if;
  update public.agent_booking_requests set status = 'cancelled', updated_at = now() where id = r.id;
  update public.agent_commission_entries set status = 'voided' where request_id = r.id and status = 'earned';
  if r.collection_mode = 'prepaid' then
    perform app_private.wallet_move(r.id, 'refund');
    update public.agent_payment_records set status = 'refunded' where request_id = r.id and status = 'collected';
  else
    update public.agent_payment_records set status = 'refund_due' where request_id = r.id and status = 'collected';
  end if;
  perform app_private.agent_request_event(r.id, 'cancelled_after_confirmation', 'confirmed', 'cancelled', 'company', 'booking cancelled after payment');
  perform app_private.write_audit('company_user', r.company_id, 'agent.booking_cancelled', 'agent_booking_request', r.id, jsonb_build_object('was', 'confirmed', 'mode', r.collection_mode));
end $$;
revoke all on function app_private.agent_cancelled_after_confirm(uuid) from public, anon, authenticated;

-- ---------- functions replaced from 0131 ----------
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
        if old.status = 'confirmed' then perform app_private.agent_cancelled_after_confirm(new.id); end if;
      end if;
    end if;
  end if;
  return new;
end $$;

create or replace function app_private.expire_agent_request(p_request uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype;
begin
  select * into r from public.agent_booking_requests where id = p_request for update;      -- caller already holds the trip lock when it matters
  if not found or r.status not in ('pending_approval','approved_awaiting_payment') or r.hold_expires_at > now() then return false; end if;
  update public.agent_booking_requests set status = 'expired', updated_at = now() where id = r.id;   -- request first: the bookings trigger then finds nothing open
  update public.bookings set status = 'cancelled', cancellation_reason = 'agent request expired' where id = r.booking_id and status = 'pending';   -- seats released once, by the counter
  perform app_private.agent_request_event(r.id, 'expired', r.status, 'expired', 'system', 'hold ended');
  perform app_private.write_audit('system', r.company_id, 'agent.booking_expired', 'agent_booking_request', r.id, jsonb_build_object('booking_id', r.booking_id, 'was', r.status));
  perform app_private.wallet_move(r.id, 'release');                                                  -- prepaid: the reserved amount goes back once; cash: no-op
  return true;
end $$;

create or replace function public.agent_cancel_booking_request(p_request uuid, p_reason text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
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
  perform app_private.wallet_move(r.id, 'release');                                                  -- a confirmed request is already refused above, so no payment can exist here
  update public.agent_booking_requests set status = 'cancelled', decision_reason = coalesce(nullif(trim(coalesce(p_reason, '')), ''), decision_reason), updated_at = now() where id = r.id;
  update public.bookings set status = 'cancelled', cancellation_reason = coalesce(nullif(trim(coalesce(p_reason, '')), ''), 'cancelled by the agent') where id = r.booking_id and status = 'pending';
  perform app_private.agent_request_event(r.id, 'cancelled', r.status, 'cancelled', 'agent', p_reason);
  perform app_private.write_audit('agent_user', r.company_id, 'agent.booking_cancelled', 'agent_booking_request', r.id, jsonb_build_object('was', r.status));
  return jsonb_build_object('request_id', r.id, 'status', 'cancelled', 'already_cancelled', false);
end $$;

create or replace function app_private.decide_agent_booking(p_request uuid, p_approve boolean, p_reason text, p_type text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; v_trip public.trips%rowtype; v_reason text := nullif(trim(coalesce(p_reason, '')), ''); v_new text := case when p_approve then 'approved_awaiting_payment' else 'rejected' end;
begin
  if length(coalesce(p_reason, '')) > 500 then raise exception 'input too long' using errcode = '22023'; end if;
  if (not p_approve or p_type = 'platform') and v_reason is null then raise exception 'a reason is required' using errcode = '22023'; end if;
  select trip_id, company_id into r.trip_id, r.company_id from public.agent_booking_requests where id = p_request;
  if r.trip_id is null then raise exception 'request not found' using errcode = 'P0002'; end if;
  select * into v_trip from public.trips t where t.id = r.trip_id and t.company_id = r.company_id for update;      -- trip first
  select * into r from public.agent_booking_requests where id = p_request for update;

  if r.status = v_new or (p_approve and r.status = 'confirmed') then return jsonb_build_object('request_id', r.id, 'status', r.status, 'already_decided', true); end if;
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
    perform app_private.wallet_move(r.id, 'release');
  end if;
  perform app_private.agent_request_event(r.id, case when p_approve then 'approved' else 'rejected' end, r.status, v_new, p_type, v_reason);
  perform app_private.write_audit(case when p_type = 'platform' then 'platform_user' else 'company_user' end, r.company_id,
    case when p_approve then 'agent.booking_approved' else 'agent.booking_rejected' end, 'agent_booking_request', r.id,
    jsonb_build_object('approver_type', p_type, 'reason', v_reason));
  if p_approve and r.collection_mode = 'prepaid' then perform app_private.agent_confirm(r.id, null); v_new := 'confirmed'; end if;   -- funds are already reserved: confirm now
  return jsonb_build_object('request_id', r.id, 'status', v_new, 'already_decided', false);
end $$;

drop function public.agent_create_booking_request(uuid, uuid, uuid, text, text, integer, text, uuid, uuid, integer);
create function public.agent_create_booking_request(p_agent uuid, p_branch uuid, p_trip uuid, p_customer_name text, p_customer_phone text, p_seats integer,
  p_collection_mode text, p_idempotency_key text, p_pickup_stop_id uuid default null, p_dropoff_stop_id uuid default null, p_bags integer default 0) returns jsonb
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
  if p_collection_mode is null or p_collection_mode not in ('cash','prepaid') then raise exception 'invalid collection mode' using errcode = '22023'; end if;
  if v_bags < 0 or v_bags > 50 then raise exception 'invalid bags' using errcode = '22023'; end if;
  if v_key is null or length(v_key) < 8 or length(v_key) > 128 then raise exception 'invalid idempotency key' using errcode = '22023'; end if;

  select t.company_id into v_company from public.trips t where t.id = p_trip;
  if v_company is null then raise exception 'trip not found' using errcode = 'P0002'; end if;

  -- retry of a finished request: same agent, same key, same content
  select * into v_req from public.agent_booking_requests r where r.agent_id = p_agent and r.idempotency_key = v_key;
  if found then
    if v_req.trip_id <> p_trip or v_req.collection_mode <> p_collection_mode or not exists (select 1 from public.bookings b join public.customers c on c.id = b.customer_id
         where b.id = v_req.booking_id and b.seats_count = p_seats and b.bags_count = v_bags and c.phone = v_phone) then
      raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
    return jsonb_build_object('request_id', v_req.id, 'booking_id', v_req.booking_id, 'status', v_req.status, 'hold_expires_at', v_req.hold_expires_at, 'idempotent_replay', true);
  end if;

  select * into v_trip from public.trips t where t.id = p_trip and t.company_id = v_company for update;      -- serialises everyone on this trip's seats
  select * into v_req from public.agent_booking_requests r where r.agent_id = p_agent and r.idempotency_key = v_key;   -- may have committed while we waited
  if found then
    if v_req.trip_id <> p_trip or v_req.collection_mode <> p_collection_mode then raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
    return jsonb_build_object('request_id', v_req.id, 'booking_id', v_req.booking_id, 'status', v_req.status, 'hold_expires_at', v_req.hold_expires_at, 'idempotent_replay', true);
  end if;

  select a.id into v_agr from public.agent_operator_agreements a where a.agent_id = p_agent and a.company_id = v_company and a.status = 'active' and p_collection_mode = any(a.payment_modes);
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

  insert into public.agent_booking_requests (agent_id, branch_id, agent_user_id, company_id, agreement_id, trip_id, booking_id, hold_expires_at, idempotency_key, collection_mode)
  values (p_agent, p_branch, v_au, v_company, v_agr, p_trip, v_bid, now() + interval '30 minutes', v_key, p_collection_mode) returning id into v_rid;
  if p_collection_mode = 'prepaid' then perform app_private.wallet_move(v_rid, 'reserve'); end if;       -- raises 'not enough wallet balance' and rolls everything back
  perform app_private.agent_request_event(v_rid, 'created', null, 'pending_approval', 'agent', null);
  perform app_private.write_audit('agent_user', v_company, 'agent.booking_requested', 'agent_booking_request', v_rid,
    jsonb_build_object('agent_id', p_agent, 'trip_id', p_trip, 'seats', p_seats, 'bags', v_bags, 'reference', v_ref));
  return jsonb_build_object('request_id', v_rid, 'booking_id', v_bid, 'reference', v_ref, 'status', 'pending_approval', 'collection_mode', p_collection_mode,
    'hold_expires_at', now() + interval '30 minutes', 'total_amount', v_trip.price * p_seats, 'currency', v_set.currency, 'idempotent_replay', false);
end $$;

drop function public.agent_my_booking_requests(uuid);
drop function public.company_agent_booking_requests();
create function public.agent_my_booking_requests(p_agent uuid) returns table (id uuid, reference text, status text, hold_expires_at timestamptz, company_name text, route_name text,
  departure_at timestamptz, customer_name text, customer_phone text, seats int, bags int, total_amount numeric, currency text, decision_reason text, created_at timestamptz, collection_mode text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.bookings.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select r.id, b.reference::text, r.status, r.hold_expires_at, co.name::text, ro.name::text, t.departure_at, cu.full_name::text, cu.phone::text, b.seats_count::int, b.bags_count::int, b.total_amount, b.currency::text, r.decision_reason, r.created_at, r.collection_mode
    from public.agent_booking_requests r join public.bookings b on b.id = r.booking_id join public.customers cu on cu.id = b.customer_id
    join public.trips t on t.id = r.trip_id join public.routes ro on ro.id = t.route_id join public.companies co on co.id = r.company_id
   where r.agent_id = p_agent and app_private.agent_branch_ok(r.agent_id, r.branch_id) order by r.created_at desc limit 200;
end $$;

create function public.company_agent_booking_requests() returns table (id uuid, reference text, status text, hold_expires_at timestamptz, agent_name text, branch_name text, route_name text,
  departure_at timestamptz, customer_name text, customer_phone text, seats int, bags int, total_amount numeric, currency text, decision_reason text, approver_type text, created_at timestamptz, collection_mode text)
language sql stable security definer set search_path = '' as $$
  select r.id, b.reference::text, r.status, r.hold_expires_at, g.name::text, br.name::text, ro.name::text, t.departure_at, cu.full_name::text, cu.phone::text, b.seats_count::int, b.bags_count::int, b.total_amount, b.currency::text, r.decision_reason, r.approver_type, r.created_at, r.collection_mode
    from public.agent_booking_requests r join public.bookings b on b.id = r.booking_id join public.customers cu on cu.id = b.customer_id
    join public.trips t on t.id = r.trip_id join public.routes ro on ro.id = t.route_id join public.agents g on g.id = r.agent_id join public.agent_branches br on br.id = r.branch_id
   where r.company_id in (select c from app_private.current_company_ids() c) and app_private.has_permission(r.company_id, 'agents.read')
   order by r.created_at desc limit 200
$$;


-- ---------- agent staff record the cash ----------
create function public.agent_record_cash_collection(p_request uuid, p_reference text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; v_trip uuid; v_ref text := nullif(trim(coalesce(p_reference, '')), '');
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if length(coalesce(v_ref, '')) > 60 then raise exception 'input too long' using errcode = '22023'; end if;
  select trip_id into v_trip from public.agent_booking_requests where id = p_request;
  if v_trip is null then raise exception 'request not found' using errcode = 'P0002'; end if;
  perform 1 from public.trips t where t.id = v_trip for update;                                    -- trip first
  select * into r from public.agent_booking_requests where id = p_request for update;
  if not app_private.has_agent_permission(r.agent_id, 'agent.collections.create') or not app_private.agent_branch_ok(r.agent_id, r.branch_id) then
    raise exception 'request not found' using errcode = 'P0002'; end if;
  if r.collection_mode <> 'cash' then raise exception 'this request is paid from the wallet' using errcode = '23514'; end if;
  if r.status = 'confirmed' then return jsonb_build_object('request_id', r.id, 'status', 'confirmed', 'already_recorded', true); end if;
  if r.status in ('pending_approval','approved_awaiting_payment') and r.hold_expires_at <= now() then
    perform app_private.expire_agent_request(r.id);
    return jsonb_build_object('request_id', r.id, 'status', 'expired', 'already_recorded', false);
  end if;
  if r.status <> 'approved_awaiting_payment' then raise exception 'request is not approved' using errcode = '23514'; end if;
  perform app_private.agent_confirm(r.id, v_ref);
  return jsonb_build_object('request_id', r.id, 'status', 'confirmed', 'already_recorded', false);
end $$;

-- ---------- MALAKY records a top-up after checking the money reached the company ----------
create function public.admin_wallet_topup(p_agent uuid, p_company uuid, p_amount numeric, p_reference text, p_idempotency_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare w public.agent_wallet_accounts%rowtype; v_ref text := trim(coalesce(p_reference, '')); v_key text := trim(coalesce(p_idempotency_key, '')); v_tx public.agent_wallet_transactions%rowtype;
begin
  perform app_private.assert_platform(array['super_admin']);
  if p_amount is null or p_amount <= 0 or p_amount > 10000000 or p_amount <> round(p_amount, 2) then raise exception 'invalid amount' using errcode = '22023'; end if;
  if length(v_ref) not between 3 and 80 or length(v_key) not between 8 and 128 then raise exception 'invalid reference or idempotency key' using errcode = '22023'; end if;
  if not exists (select 1 from public.agent_operator_agreements a where a.agent_id = p_agent and a.company_id = p_company and a.status = 'active') then
    raise exception 'no active agreement between this agent and company' using errcode = '23514'; end if;
  insert into public.agent_wallet_accounts (agent_id, company_id) values (p_agent, p_company) on conflict (agent_id, company_id, currency) do nothing;
  select * into w from public.agent_wallet_accounts where agent_id = p_agent and company_id = p_company and currency = 'EGP' for update;
  select * into v_tx from public.agent_wallet_transactions where wallet_id = w.id and idempotency_key = 'topup:' || v_key;
  if found then
    if v_tx.amount <> p_amount or v_tx.reference <> v_ref then raise exception 'idempotency key reused with a different top-up' using errcode = '23505'; end if;
    return jsonb_build_object('wallet_id', w.id, 'available_balance', w.available_balance, 'idempotent_replay', true);
  end if;
  if w.status <> 'active' then raise exception 'wallet is frozen' using errcode = '23514'; end if;
  update public.agent_wallet_accounts set available_balance = available_balance + p_amount, updated_at = now() where id = w.id returning * into w;
  insert into public.agent_wallet_transactions (wallet_id, company_id, transaction_type, amount, reference, idempotency_key, created_by)
  values (w.id, w.company_id, 'topup', p_amount, v_ref, 'topup:' || v_key, auth.uid());                     -- same bank reference twice in one wallet: unique violation, nothing moves
  perform app_private.audit_platform(p_company, 'agent.wallet_topup', 'agent_wallet', w.id, null, jsonb_build_object('amount', p_amount, 'reference', v_ref));
  return jsonb_build_object('wallet_id', w.id, 'available_balance', w.available_balance, 'idempotent_replay', false);
end $$;

-- ---------- reads ----------
create function public.agent_my_wallets(p_agent uuid) returns table (id uuid, company_name text, currency text, available_balance numeric, reserved_balance numeric, status text) language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.wallet.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select w.id, co.name::text, w.currency, w.available_balance, w.reserved_balance, w.status
    from public.agent_wallet_accounts w join public.companies co on co.id = w.company_id where w.agent_id = p_agent order by co.name;
end $$;
create function public.company_agent_wallets() returns table (id uuid, agent_name text, currency text, available_balance numeric, reserved_balance numeric, status text) language sql stable security definer set search_path = '' as $$
  select w.id, g.name::text, w.currency, w.available_balance, w.reserved_balance, w.status
    from public.agent_wallet_accounts w join public.agents g on g.id = w.agent_id
   where w.company_id in (select c from app_private.current_company_ids() c) and app_private.has_permission(w.company_id, 'agents.read') order by g.name
$$;

revoke all on function public.agent_create_booking_request(uuid, uuid, uuid, text, text, integer, text, text, uuid, uuid, integer), public.agent_record_cash_collection(uuid, text),
  public.admin_wallet_topup(uuid, uuid, numeric, text, text), public.agent_my_wallets(uuid), public.company_agent_wallets(),
  public.agent_my_booking_requests(uuid), public.company_agent_booking_requests() from public, anon;
grant execute on function public.agent_create_booking_request(uuid, uuid, uuid, text, text, integer, text, text, uuid, uuid, integer), public.agent_record_cash_collection(uuid, text),
  public.admin_wallet_topup(uuid, uuid, numeric, text, text), public.agent_my_wallets(uuid), public.company_agent_wallets(),
  public.agent_my_booking_requests(uuid), public.company_agent_booking_requests() to authenticated;
