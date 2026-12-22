-- 0133: sales agents, phase 4b. Settlements between an agent and a company.
-- WHAT: tables agent_settlements + agent_settlement_items (RLS select-only, tenant guard, immutable once closed); RPCs company_create_agent_settlement,
--   company_close_agent_settlement, company_record_settlement_payment, company_cancel_agent_settlement; reads company_agent_settlements,
--   agent_my_settlements, agent_settlement_items; agent_cancelled_after_confirm now refuses a sale that sits in a closed settlement.
-- RULES: one settlement = one agreement (agent + company), a finished date range (Africa/Cairo days, ended before today, at most 93 days, no overlap with
--   another live settlement). Only commission entries that are 'earned', whose payment is 'collected' and whose trip has already departed are taken;
--   an entry can sit in at most one settlement ever (unique) and is freed only when a DRAFT is cancelled.
--   Signed amounts, positive = the agent owes the company, negative = the company owes the agent:
--   cash sale   -> operator_amount = gross - commission   (the agent holds the cash and keeps the commission)
--   prepaid sale-> operator_amount = -commission           (the company already holds the money through the top-up and owes the commission)
--   operator_net_due = sum of items. Preparation (draft -> closed) is separate from payment (closed -> settled with a reference); no partial payment in v1.
--   A closed or settled settlement and its items cannot change; a correction is a separate, documented entry in a later settlement (not built yet).
--   The company creates, closes and records the payment (it is the party that receives or pays); MALAKY and the agent read. (ASSUMPTION, easy to change: MALAKY approval step.)
-- NOT HERE: refunds with policy (4c), screens (phase 5), automatic scheduled creation from the agreement cycle.
-- ROLLBACK: restore agent_cancelled_after_confirm from 0132; drop the RPCs; drop table agent_settlement_items, agent_settlements. Only safe while no settlement exists.
set search_path = public, extensions;

create table public.agent_settlements (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.agents(id) on delete restrict,
  company_id uuid not null,
  agreement_id uuid not null,
  currency text not null default 'EGP' check (currency = 'EGP'),
  period_start date not null,
  period_end date not null,
  status text not null default 'draft' check (status in ('draft','closed','settled','cancelled')),
  gross_sales numeric(12,2) not null default 0,
  commission_total numeric(12,2) not null default 0,
  operator_net_due numeric(12,2) not null default 0,
  amount_settled numeric(12,2),
  payment_reference text check (payment_reference is null or length(payment_reference) between 3 and 120),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  closed_by uuid references public.profiles(id) on delete set null,
  closed_at timestamptz,
  settled_by uuid references public.profiles(id) on delete set null,
  settled_at timestamptz,
  cancel_reason text check (cancel_reason is null or length(cancel_reason) <= 500),
  foreign key (company_id, agreement_id) references public.agent_operator_agreements(company_id, id),
  unique (company_id, id),
  check (period_end >= period_start and period_end - period_start <= 92),
  check ((status = 'settled') = (amount_settled is not null and payment_reference is not null and settled_at is not null))
);
create index agent_settlements_company_idx on public.agent_settlements(company_id, created_at desc);
create index agent_settlements_agent_idx on public.agent_settlements(agent_id, created_at desc);
create table public.agent_settlement_items (
  id uuid primary key default gen_random_uuid(),
  settlement_id uuid not null,
  company_id uuid not null,
  request_id uuid not null references public.agent_booking_requests(id) on delete restrict,
  booking_id uuid not null,
  commission_entry_id uuid not null unique references public.agent_commission_entries(id) on delete restrict,
  collection_mode text not null check (collection_mode in ('cash','prepaid')),
  gross_amount numeric(12,2) not null,
  commission_amount numeric(12,2) not null,
  operator_amount numeric(12,2) not null,
  created_at timestamptz not null default now(),
  foreign key (company_id, settlement_id) references public.agent_settlements(company_id, id),
  foreign key (company_id, booking_id) references public.bookings(company_id, id)
);
create index agent_settlement_items_settlement_idx on public.agent_settlement_items(settlement_id);

do $g$ declare t text; begin
  foreach t in array array['agent_settlements','agent_settlement_items'] loop
    execute format('create trigger "000_tenant_guard" before insert or update on public.%I for each row execute function app_private.tenant_guard()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy company_select on public.%I for select to authenticated using (app_private.has_permission(company_id, ''agents.read''))', t);
    execute format('create policy platform_select on public.%I for select to authenticated using (app_private.is_platform_user())', t);
  end loop;
end $g$;
create policy agent_select on public.agent_settlements for select to authenticated using (app_private.has_agent_permission(agent_id, 'agent.settlements.read'));
create policy agent_select on public.agent_settlement_items for select to authenticated
  using (exists (select 1 from public.agent_settlements s where s.id = settlement_id and app_private.has_agent_permission(s.agent_id, 'agent.settlements.read')));

-- closed and settled settlements are frozen; only closed -> settled may change (payment fields); items change only while the settlement is a draft
create function app_private.settlement_frozen() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.status in ('closed','settled','cancelled') then
    if old.status = 'closed' and new.status = 'settled'
       and (new.agent_id, new.company_id, new.agreement_id, new.period_start, new.period_end, new.gross_sales, new.commission_total, new.operator_net_due, new.closed_at)
           is not distinct from (old.agent_id, old.company_id, old.agreement_id, old.period_start, old.period_end, old.gross_sales, old.commission_total, old.operator_net_due, old.closed_at) then
      return new;
    end if;
    raise exception 'a % settlement cannot change', old.status using errcode = '23514';
  end if;
  return new;
end $$;
create trigger settlement_frozen before update on public.agent_settlements for each row execute function app_private.settlement_frozen();
create function app_private.settlement_items_frozen() returns trigger language plpgsql security definer set search_path = '' as $$
declare v_status text;
begin
  select status into v_status from public.agent_settlements where id = coalesce(new.settlement_id, old.settlement_id);
  if tg_op = 'UPDATE' or v_status is distinct from 'draft' then raise exception 'settlement items are final once the settlement is closed' using errcode = '23514'; end if;
  return coalesce(new, old);
end $$;
create trigger settlement_items_frozen before insert or update or delete on public.agent_settlement_items for each row execute function app_private.settlement_items_frozen();
revoke all on function app_private.settlement_frozen(), app_private.settlement_items_frozen() from public, anon, authenticated;

create function app_private.settlement_recalc(p_settlement uuid) returns void language sql security definer set search_path = '' as $$
  update public.agent_settlements s set gross_sales = coalesce(x.g, 0), commission_total = coalesce(x.c, 0), operator_net_due = coalesce(x.o, 0)
    from (select sum(gross_amount) g, sum(commission_amount) c, sum(operator_amount) o from public.agent_settlement_items where settlement_id = p_settlement) x
   where s.id = p_settlement and s.status = 'draft'
$$;
revoke all on function app_private.settlement_recalc(uuid) from public, anon, authenticated;

-- a paid sale that already sits in a closed settlement cannot be cancelled by hand; one in a draft leaves the draft
create or replace function app_private.agent_cancelled_after_confirm(p_booking uuid) returns void language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; v_set uuid; v_status text;
begin
  select * into r from public.agent_booking_requests where booking_id = p_booking and status = 'confirmed' for update;
  if not found then return; end if;
  select s.id, s.status into v_set, v_status from public.agent_settlement_items i join public.agent_settlements s on s.id = i.settlement_id where i.request_id = r.id;
  if v_status in ('closed','settled') then raise exception 'this sale is already in a closed settlement' using errcode = '23514'; end if;
  if v_set is not null then
    delete from public.agent_settlement_items where request_id = r.id;
    perform app_private.settlement_recalc(v_set);
  end if;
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

-- ---------- helpers ----------
create function app_private.settlement_company_write(p_settlement uuid) returns public.agent_settlements language plpgsql security definer set search_path = '' as $$
declare s public.agent_settlements%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select * into s from public.agent_settlements where id = p_settlement for update;
  if not found or not app_private.has_permission(s.company_id, 'agents.write') or not app_private.is_company_active(s.company_id) then
    raise exception 'settlement not found' using errcode = 'P0002'; end if;
  return s;
end $$;
revoke all on function app_private.settlement_company_write(uuid) from public, anon, authenticated;

-- ---------- create ----------
create function public.company_create_agent_settlement(p_agreement uuid, p_period_start date, p_period_end date) returns jsonb language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype; v_id uuid; v_today date := (now() at time zone 'Africa/Cairo')::date; n int;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select * into a from public.agent_operator_agreements where id = p_agreement;
  if not found or not app_private.has_permission(a.company_id, 'agents.write') or not app_private.is_company_active(a.company_id) or a.status in ('proposed','declined') then
    raise exception 'agreement not found' using errcode = 'P0002'; end if;
  if p_period_start is null or p_period_end is null or p_period_end < p_period_start or p_period_end - p_period_start > 92 or p_period_end >= v_today then
    raise exception 'the period must be finished, ordered and at most 93 days' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended('settle:' || p_agreement::text, 0));          -- two clicks at once cannot both pass the overlap check
  if exists (select 1 from public.agent_settlements s where s.agreement_id = a.id and s.status <> 'cancelled' and s.period_start <= p_period_end and s.period_end >= p_period_start) then
    raise exception 'this period overlaps another settlement' using errcode = '23514'; end if;
  insert into public.agent_settlements (agent_id, company_id, agreement_id, period_start, period_end, created_by)
  values (a.agent_id, a.company_id, a.id, p_period_start, p_period_end, auth.uid()) returning id into v_id;
  insert into public.agent_settlement_items (settlement_id, company_id, request_id, booking_id, commission_entry_id, collection_mode, gross_amount, commission_amount, operator_amount)
  select v_id, e.company_id, e.request_id, e.booking_id, e.id, r.collection_mode, e.gross_total, e.commission_amount,
         case r.collection_mode when 'cash' then e.gross_total - e.commission_amount else -e.commission_amount end
    from public.agent_commission_entries e
    join public.agent_booking_requests r on r.id = e.request_id
    join public.agent_payment_records p on p.request_id = e.request_id and p.status = 'collected'
    join public.trips t on t.id = r.trip_id
   where e.agent_id = a.agent_id and e.company_id = a.company_id and e.status = 'earned' and t.departure_at < now()
     and (e.created_at at time zone 'Africa/Cairo')::date between p_period_start and p_period_end
     and not exists (select 1 from public.agent_settlement_items i where i.commission_entry_id = e.id);
  get diagnostics n = row_count;
  if n = 0 then raise exception 'nothing to settle in this period' using errcode = '22023'; end if;
  perform app_private.settlement_recalc(v_id);
  perform app_private.write_audit('company_user', a.company_id, 'agent.settlement_created', 'agent_settlement', v_id, jsonb_build_object('items', n, 'from', p_period_start, 'to', p_period_end));
  return (select jsonb_build_object('settlement_id', s.id, 'items', n, 'gross_sales', s.gross_sales, 'commission_total', s.commission_total, 'operator_net_due', s.operator_net_due) from public.agent_settlements s where s.id = v_id);
end $$;

-- ---------- close (freeze) ----------
create function public.company_close_agent_settlement(p_settlement uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.agent_settlements%rowtype; v_bad int; v_sum numeric;
begin
  s := app_private.settlement_company_write(p_settlement);
  if s.status in ('closed','settled') then return jsonb_build_object('settlement_id', s.id, 'status', s.status, 'already_closed', true); end if;
  if s.status <> 'draft' then raise exception 'settlement is %', s.status using errcode = '23514'; end if;
  select count(*) into v_bad from public.agent_settlement_items i join public.agent_commission_entries e on e.id = i.commission_entry_id
    join public.agent_payment_records p on p.request_id = i.request_id
   where i.settlement_id = s.id and (e.status <> 'earned' or p.status <> 'collected' or e.gross_total <> i.gross_amount or e.commission_amount <> i.commission_amount);
  select coalesce(sum(operator_amount), 0) into v_sum from public.agent_settlement_items where settlement_id = s.id;
  if v_bad > 0 or v_sum <> s.operator_net_due or not exists (select 1 from public.agent_settlement_items where settlement_id = s.id) then
    raise exception 'settlement items do not match their sales' using errcode = '23514'; end if;
  update public.agent_settlements set status = 'closed', closed_by = auth.uid(), closed_at = now() where id = s.id;
  perform app_private.write_audit('company_user', s.company_id, 'agent.settlement_closed', 'agent_settlement', s.id, jsonb_build_object('net', s.operator_net_due));
  return jsonb_build_object('settlement_id', s.id, 'status', 'closed', 'operator_net_due', s.operator_net_due, 'already_closed', false);
end $$;

-- ---------- payment proof ----------
create function public.company_record_settlement_payment(p_settlement uuid, p_reference text, p_amount numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.agent_settlements%rowtype; v_ref text := trim(coalesce(p_reference, ''));
begin
  s := app_private.settlement_company_write(p_settlement);
  if length(v_ref) not between 3 and 120 then raise exception 'a payment reference is required' using errcode = '22023'; end if;
  if s.status = 'settled' then
    if s.payment_reference = v_ref and s.amount_settled = p_amount then return jsonb_build_object('settlement_id', s.id, 'status', 'settled', 'already_recorded', true); end if;
    raise exception 'settlement is already settled with another reference' using errcode = '23505';
  end if;
  if s.status <> 'closed' then raise exception 'close the settlement first' using errcode = '23514'; end if;
  if p_amount is null or p_amount <> abs(s.operator_net_due) then raise exception 'the amount must equal the settlement net' using errcode = '22023'; end if;
  update public.agent_settlements set status = 'settled', amount_settled = p_amount, payment_reference = v_ref, settled_by = auth.uid(), settled_at = now() where id = s.id;
  perform app_private.write_audit('company_user', s.company_id, 'agent.settlement_settled', 'agent_settlement', s.id, jsonb_build_object('amount', p_amount, 'reference', v_ref, 'direction', case when s.operator_net_due >= 0 then 'agent_pays_company' else 'company_pays_agent' end));
  return jsonb_build_object('settlement_id', s.id, 'status', 'settled', 'already_recorded', false);
end $$;

-- ---------- cancel a draft ----------
create function public.company_cancel_agent_settlement(p_settlement uuid, p_reason text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.agent_settlements%rowtype;
begin
  s := app_private.settlement_company_write(p_settlement);
  if length(coalesce(p_reason, '')) > 500 then raise exception 'input too long' using errcode = '22023'; end if;
  if s.status = 'cancelled' then return jsonb_build_object('settlement_id', s.id, 'status', 'cancelled', 'already_cancelled', true); end if;
  if s.status <> 'draft' then raise exception 'only a draft settlement can be cancelled' using errcode = '23514'; end if;
  delete from public.agent_settlement_items where settlement_id = s.id;                       -- frees the sales for another settlement
  update public.agent_settlements set status = 'cancelled', cancel_reason = nullif(trim(coalesce(p_reason, '')), '') where id = s.id;
  perform app_private.write_audit('company_user', s.company_id, 'agent.settlement_cancelled', 'agent_settlement', s.id, jsonb_build_object('reason', nullif(trim(coalesce(p_reason, '')), '')));
  return jsonb_build_object('settlement_id', s.id, 'status', 'cancelled', 'already_cancelled', false);
end $$;

-- ---------- reads ----------
create function public.company_agent_settlements() returns table (id uuid, agent_name text, period_start date, period_end date, status text, gross_sales numeric, commission_total numeric,
  operator_net_due numeric, amount_settled numeric, payment_reference text, created_at timestamptz, settled_at timestamptz) language sql stable security definer set search_path = '' as $$
  select s.id, g.name::text, s.period_start, s.period_end, s.status, s.gross_sales, s.commission_total, s.operator_net_due, s.amount_settled, s.payment_reference, s.created_at, s.settled_at
    from public.agent_settlements s join public.agents g on g.id = s.agent_id
   where s.company_id in (select c from app_private.current_company_ids() c) and app_private.has_permission(s.company_id, 'agents.read') order by s.created_at desc limit 200
$$;
create function public.agent_my_settlements(p_agent uuid) returns table (id uuid, company_name text, period_start date, period_end date, status text, gross_sales numeric, commission_total numeric,
  operator_net_due numeric, amount_settled numeric, payment_reference text, created_at timestamptz, settled_at timestamptz) language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.settlements.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select s.id, co.name::text, s.period_start, s.period_end, s.status, s.gross_sales, s.commission_total, s.operator_net_due, s.amount_settled, s.payment_reference, s.created_at, s.settled_at
    from public.agent_settlements s join public.companies co on co.id = s.company_id where s.agent_id = p_agent and s.status <> 'cancelled' order by s.created_at desc limit 200;
end $$;
create function public.agent_settlement_lines(p_settlement uuid) returns table (reference text, collection_mode text, departure_at timestamptz, gross_amount numeric, commission_amount numeric, operator_amount numeric)
language plpgsql stable security definer set search_path = '' as $$
declare s public.agent_settlements%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select * into s from public.agent_settlements where id = p_settlement;
  if not found or not (app_private.has_permission(s.company_id, 'agents.read') or app_private.has_agent_permission(s.agent_id, 'agent.settlements.read') or app_private.is_platform_user()) then
    raise exception 'settlement not found' using errcode = 'P0002'; end if;
  return query select b.reference::text, i.collection_mode, t.departure_at, i.gross_amount, i.commission_amount, i.operator_amount
    from public.agent_settlement_items i join public.bookings b on b.id = i.booking_id join public.agent_booking_requests r on r.id = i.request_id join public.trips t on t.id = r.trip_id
   where i.settlement_id = p_settlement order by t.departure_at, b.reference;
end $$;

revoke all on function public.company_create_agent_settlement(uuid, date, date), public.company_close_agent_settlement(uuid), public.company_record_settlement_payment(uuid, text, numeric),
  public.company_cancel_agent_settlement(uuid, text), public.company_agent_settlements(), public.agent_my_settlements(uuid), public.agent_settlement_lines(uuid) from public, anon;
grant execute on function public.company_create_agent_settlement(uuid, date, date), public.company_close_agent_settlement(uuid), public.company_record_settlement_payment(uuid, text, numeric),
  public.company_cancel_agent_settlement(uuid, text), public.company_agent_settlements(), public.agent_my_settlements(uuid), public.agent_settlement_lines(uuid) to authenticated;
