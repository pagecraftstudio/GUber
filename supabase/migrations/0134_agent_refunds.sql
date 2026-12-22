-- 0134: sales agents, phase 4c. Agent-initiated refund requests under the company's cancellation policy.
-- WHAT: agent_payment_records.refund_window_hours (policy snapshot taken when the sale is paid); table agent_refund_requests (RLS select-only, tenant guard);
--   RPCs agent_create_refund_request, company_decide_agent_refund; reads agent_my_refund_requests, company_agent_refund_requests.
-- RULES: a refund request always covers the WHOLE paid sale (v1, no partial refunds). The agent asks while the trip has not departed. The policy is the company's
--   cancellation_window_hours as it was when the sale was paid: refund allowed in full if the trip departs at least that many hours later, else 0.
--   The snapshot (window, allowed amount) is stored on the request. The company decides (agents.write); it may approve outside the policy (its money, its call),
--   the decision and policy_allowed_amount stay on the row. Approval cancels the booking through the normal path (seats released, tickets void, commission voided,
--   prepaid -> wallet refund, cash -> the agent hands the cash back to the customer and the payment record becomes 'refunded'), so a refunded sale never enters a settlement.
--   A sale already in a closed/settled settlement cannot be refunded (error from agent_cancelled_after_confirm); a correction entry is a later phase. One open request per sale.
-- NOT HERE: partial refunds, MALAKY decision, processing/failed states (the check allows them for a later payment-provider phase), screens (phase 5).
-- ROLLBACK: drop the RPCs, the table, the trigger and the column. Only safe while no refund request exists.
set search_path = public, extensions;

alter table public.agent_payment_records add column refund_window_hours integer check (refund_window_hours is null or refund_window_hours >= 0);
create function app_private.payment_record_policy() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  select s.cancellation_window_hours into new.refund_window_hours from public.company_settings s where s.company_id = new.company_id;
  return new;
end $$;
create trigger payment_record_policy before insert on public.agent_payment_records for each row execute function app_private.payment_record_policy();
revoke all on function app_private.payment_record_policy() from public, anon, authenticated;

create table public.agent_refund_requests (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.agent_booking_requests(id) on delete restrict,
  booking_id uuid not null,
  agent_id uuid not null references public.agents(id) on delete restrict,
  company_id uuid not null references public.companies(id) on delete restrict,
  requested_amount numeric(12,2) not null check (requested_amount > 0),
  policy_window_hours integer not null check (policy_window_hours >= 0),
  policy_allowed_amount numeric(12,2) not null check (policy_allowed_amount >= 0),
  status text not null default 'requested' check (status in ('requested','approved','rejected','processing','completed','failed')),
  reason text check (reason is null or length(reason) <= 500),
  decision_reason text check (decision_reason is null or length(decision_reason) <= 500),
  requested_by uuid references public.profiles(id) on delete set null,
  decided_by uuid references public.profiles(id) on delete set null,
  decided_at timestamptz,
  refunded_at timestamptz,
  created_at timestamptz not null default now(),
  foreign key (company_id, booking_id) references public.bookings(company_id, id)
);
create unique index agent_refund_one_open on public.agent_refund_requests(request_id) where status = 'requested';
create index agent_refund_company_idx on public.agent_refund_requests(company_id, created_at desc);
create index agent_refund_agent_idx on public.agent_refund_requests(agent_id, created_at desc);
create trigger "000_tenant_guard" before insert or update on public.agent_refund_requests for each row execute function app_private.tenant_guard();
alter table public.agent_refund_requests enable row level security;
grant select on public.agent_refund_requests to authenticated;
create policy company_select on public.agent_refund_requests for select to authenticated using (app_private.has_permission(company_id, 'agents.read'));
create policy platform_select on public.agent_refund_requests for select to authenticated using (app_private.is_platform_user());
create policy agent_select on public.agent_refund_requests for select to authenticated using (app_private.has_agent_permission(agent_id, 'agent.bookings.read'));

create function public.agent_create_refund_request(p_request uuid, p_reason text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.agent_booking_requests%rowtype; v_trip public.trips%rowtype; pr public.agent_payment_records%rowtype; v_win int; v_allowed numeric; v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if length(coalesce(p_reason, '')) > 500 then raise exception 'input too long' using errcode = '22023'; end if;
  select trip_id into v_trip.id from public.agent_booking_requests where id = p_request;
  if v_trip.id is null then raise exception 'request not found' using errcode = 'P0002'; end if;
  select * into v_trip from public.trips where id = v_trip.id for update;                       -- trip first
  select * into r from public.agent_booking_requests where id = p_request for update;
  if not app_private.has_agent_permission(r.agent_id, 'agent.bookings.cancel') or not app_private.agent_branch_ok(r.agent_id, r.branch_id) then
    raise exception 'request not found' using errcode = 'P0002'; end if;
  select * into pr from public.agent_payment_records where request_id = r.id;
  if r.status <> 'confirmed' or pr.status is distinct from 'collected' then raise exception 'only a paid sale can be refunded' using errcode = '23514'; end if;
  if v_trip.departure_at <= now() or v_trip.status not in ('scheduled','boarding') then raise exception 'the trip has already departed' using errcode = '23514'; end if;
  v_win := coalesce(pr.refund_window_hours, (select s.cancellation_window_hours from public.company_settings s where s.company_id = r.company_id), 24);
  v_allowed := case when v_trip.departure_at - now() >= make_interval(hours => v_win) then pr.amount else 0 end;
  begin
    insert into public.agent_refund_requests (request_id, booking_id, agent_id, company_id, requested_amount, policy_window_hours, policy_allowed_amount, reason, requested_by)
    values (r.id, r.booking_id, r.agent_id, r.company_id, pr.amount, v_win, v_allowed, nullif(trim(coalesce(p_reason, '')), ''), auth.uid()) returning id into v_id;
  exception when unique_violation then raise exception 'a refund request is already open for this sale' using errcode = '23505'; end;
  perform app_private.agent_request_event(r.id, 'refund_requested', 'confirmed', 'confirmed', 'agent', p_reason);
  perform app_private.write_audit('agent_user', r.company_id, 'agent.refund_requested', 'agent_refund_request', v_id,
    jsonb_build_object('amount', pr.amount, 'policy_allowed', v_allowed, 'window_hours', v_win));
  return jsonb_build_object('refund_id', v_id, 'requested_amount', pr.amount, 'policy_allowed_amount', v_allowed);
end $$;

create function public.company_decide_agent_refund(p_refund uuid, p_approve boolean, p_reason text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare f public.agent_refund_requests%rowtype; v_trip uuid; v_mode text; v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if length(coalesce(p_reason, '')) > 500 then raise exception 'input too long' using errcode = '22023'; end if;
  select r.trip_id into v_trip from public.agent_refund_requests f2 join public.agent_booking_requests r on r.id = f2.request_id where f2.id = p_refund;
  if v_trip is null then raise exception 'refund request not found' using errcode = 'P0002'; end if;
  perform 1 from public.trips t where t.id = v_trip for update;                                  -- trip first
  select * into f from public.agent_refund_requests where id = p_refund for update;
  if not app_private.has_permission(f.company_id, 'agents.write') or not app_private.is_company_active(f.company_id) then
    raise exception 'refund request not found' using errcode = 'P0002'; end if;
  if f.status <> 'requested' then raise exception 'refund request already decided' using errcode = '23514'; end if;
  if not p_approve and v_reason is null then raise exception 'a reason is required to reject' using errcode = '22023'; end if;

  if p_approve then
    -- the normal cancellation path does the work: seats, tickets, commission, wallet refund / refund_due; it refuses a sale in a closed settlement
    perform 1 from public.bookings b where b.id = f.booking_id and b.status = 'confirmed' for update;
    if not found then raise exception 'the sale is no longer active' using errcode = '23514'; end if;
    update public.bookings set status = 'cancelled', cancelled_at = now(), cancelled_by = auth.uid(), cancellation_reason = coalesce(v_reason, 'agent refund approved') where id = f.booking_id;
    select collection_mode into v_mode from public.agent_booking_requests where id = f.request_id;
    update public.agent_payment_records set status = 'refunded' where request_id = f.request_id and status = 'refund_due';   -- cash handed back by the agent
    update public.agent_refund_requests set status = 'completed', decision_reason = v_reason, decided_by = auth.uid(), decided_at = now(), refunded_at = now() where id = f.id;
  else
    update public.agent_refund_requests set status = 'rejected', decision_reason = v_reason, decided_by = auth.uid(), decided_at = now() where id = f.id;
  end if;
  perform app_private.agent_request_event(f.request_id, case when p_approve then 'refund_approved' else 'refund_rejected' end, null, null, 'company', v_reason);
  perform app_private.write_audit('company_user', f.company_id, case when p_approve then 'agent.refund_approved' else 'agent.refund_rejected' end, 'agent_refund_request', f.id,
    jsonb_build_object('amount', f.requested_amount, 'policy_allowed', f.policy_allowed_amount, 'outside_policy', p_approve and f.requested_amount > f.policy_allowed_amount));
  return jsonb_build_object('refund_id', f.id, 'status', case when p_approve then 'completed' else 'rejected' end);
end $$;

create function public.agent_my_refund_requests(p_agent uuid) returns table (id uuid, request_id uuid, reference text, status text, requested_amount numeric, policy_allowed_amount numeric,
  policy_window_hours int, reason text, decision_reason text, created_at timestamptz, decided_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.bookings.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select f.id, f.request_id, b.reference::text, f.status, f.requested_amount, f.policy_allowed_amount, f.policy_window_hours, f.reason, f.decision_reason, f.created_at, f.decided_at
    from public.agent_refund_requests f join public.bookings b on b.id = f.booking_id join public.agent_booking_requests r on r.id = f.request_id
   where f.agent_id = p_agent and app_private.agent_branch_ok(r.agent_id, r.branch_id) order by f.created_at desc limit 200;
end $$;
create function public.company_agent_refund_requests() returns table (id uuid, request_id uuid, reference text, agent_name text, status text, requested_amount numeric,
  policy_allowed_amount numeric, policy_window_hours int, reason text, decision_reason text, created_at timestamptz, decided_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select f.id, f.request_id, b.reference::text, g.name::text, f.status, f.requested_amount, f.policy_allowed_amount, f.policy_window_hours, f.reason, f.decision_reason, f.created_at, f.decided_at
    from public.agent_refund_requests f join public.bookings b on b.id = f.booking_id join public.agents g on g.id = f.agent_id
   where f.company_id in (select c from app_private.current_company_ids() c) and app_private.has_permission(f.company_id, 'agents.read')
   order by f.created_at desc limit 200
$$;

revoke all on function public.agent_create_refund_request(uuid, text), public.company_decide_agent_refund(uuid, boolean, text),
  public.agent_my_refund_requests(uuid), public.company_agent_refund_requests() from public, anon;
grant execute on function public.agent_create_refund_request(uuid, text), public.company_decide_agent_refund(uuid, boolean, text),
  public.agent_my_refund_requests(uuid), public.company_agent_refund_requests() to authenticated;
