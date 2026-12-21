-- 0130: MASAR Agents, phase 2: agreements between a sales agent and a transport company (who may sell what, at which commission).
-- DECISIONS (owner): MALAKY proposes (agent, company, base rate, min/max, payment modes, settlement cycle); the company accepts or declines and may set
--   the final rate INSIDE MALAKY's min/max; the company chooses the routes the agent may sell. Final rate = commission_rate. Sales (phase 3+) will copy it.
-- WHAT: permissions agents.read / agents.write (company owner + manager); agent_operator_agreements, agent_agreement_routes; RLS select-only;
--   RPCs: admin_propose_agreement, admin_set_agreement_limits, admin_set_agreement_status (super_admin);
--   company_respond_agreement, company_set_agreement_rate, company_set_agreement_status, company_set_agreement_routes (agents.write of the agreement's company);
--   company_agent_agreements() (company side list with agent names), agent_my_agreements(agent) (agent side list with company names);
--   app_private.agreement_allows_sale(agent, company, route) for the booking engine.
-- RULES: one open agreement (proposed/active/suspended) per agent+company; commission always within [min, max]; limits cannot be moved so that the current rate falls outside;
--   a suspension is lifted only by the side that made it (suspended_by); terminated and declined are final; the company id is read from the agreement row, never from input.
-- ROLLBACK: drop the functions above (public.* and app_private.agreement_allows_sale), drop table public.agent_agreement_routes, public.agent_operator_agreements;
--   delete from role_permissions where permission_id in (select id from permissions where key in ('agents.read','agents.write')); delete from permissions where key in ('agents.read','agents.write');
set search_path = public, extensions;

insert into permissions (key, module) values ('agents.read', 'agents'), ('agents.write', 'agents');
insert into role_permissions (role_id, permission_id)
select r.id, p.id from roles r cross join permissions p where r.key in ('owner', 'manager') and p.key in ('agents.read', 'agents.write');

create table public.agent_operator_agreements (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.agents(id) on delete restrict,
  company_id uuid not null references public.companies(id) on delete restrict,
  status text not null default 'proposed' check (status in ('proposed','active','suspended','terminated','declined')),
  platform_base_rate numeric(5,4) not null check (platform_base_rate between 0 and 1),
  min_allowed_rate numeric(5,4) not null check (min_allowed_rate between 0 and 1),
  max_allowed_rate numeric(5,4) not null check (max_allowed_rate between 0 and 1),
  commission_rate numeric(5,4) not null check (commission_rate between 0 and 1),
  payment_modes text[] not null check (cardinality(payment_modes) > 0 and payment_modes <@ array['cash','prepaid']),
  settlement_cycle text not null check (settlement_cycle in ('weekly','biweekly','monthly')),
  suspended_by text check (suspended_by in ('company','platform')),
  proposed_by uuid references public.profiles(id) on delete set null,
  accepted_by uuid references public.profiles(id) on delete set null,
  accepted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint agreement_rate_bounds check (min_allowed_rate <= platform_base_rate and platform_base_rate <= max_allowed_rate and commission_rate between min_allowed_rate and max_allowed_rate),
  constraint agreement_suspension_side check ((status = 'suspended') = (suspended_by is not null)),
  unique (company_id, id)
);
create unique index agent_agreements_one_open on public.agent_operator_agreements (agent_id, company_id) where status in ('proposed','active','suspended');
create index agent_agreements_company_idx on public.agent_operator_agreements (company_id, status);
create trigger set_updated_at before update on public.agent_operator_agreements for each row execute function app_private.set_updated_at();

create table public.agent_agreement_routes (
  agreement_id uuid not null,
  route_id uuid not null,
  company_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (agreement_id, route_id),
  foreign key (company_id, agreement_id) references public.agent_operator_agreements(company_id, id) on delete cascade,
  foreign key (company_id, route_id) references public.routes(company_id, id) on delete cascade
);
create index agent_agreement_routes_route_idx on public.agent_agreement_routes (company_id, route_id);

alter table public.agent_operator_agreements enable row level security;
alter table public.agent_agreement_routes enable row level security;
grant select on public.agent_operator_agreements, public.agent_agreement_routes to authenticated;
create policy company_select on public.agent_operator_agreements for select to authenticated using (app_private.has_permission(company_id, 'agents.read'));
create policy agent_select on public.agent_operator_agreements for select to authenticated using (app_private.has_agent_permission(agent_id, 'agent.dashboard.read'));
create policy platform_select on public.agent_operator_agreements for select to authenticated using (app_private.is_platform_user());
create policy company_select on public.agent_agreement_routes for select to authenticated using (app_private.has_permission(company_id, 'agents.read'));
create policy agent_select on public.agent_agreement_routes for select to authenticated
  using (exists (select 1 from public.agent_operator_agreements a where a.id = agreement_id and app_private.has_agent_permission(a.agent_id, 'agent.dashboard.read')));
create policy platform_select on public.agent_agreement_routes for select to authenticated using (app_private.is_platform_user());

-- ---------- helpers ----------
-- the one place that answers "may this agent sell this route of this company right now?" (phase 3 calls it; it re-checks the trip itself)
create function app_private.agreement_allows_sale(p_agent uuid, p_company uuid, p_route uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.agent_operator_agreements a join public.agent_agreement_routes r on r.agreement_id = a.id and r.company_id = a.company_id
                  join public.agents ag on ag.id = a.agent_id
                 where a.agent_id = p_agent and a.company_id = p_company and a.status = 'active' and r.route_id = p_route and ag.status = 'active' and app_private.is_company_active(a.company_id))
$$;
revoke all on function app_private.agreement_allows_sale(uuid, uuid, uuid) from public, anon;

-- loads the agreement and checks the caller really may write for ITS company
create function app_private.agreement_for_company_write(p_agreement uuid) returns public.agent_operator_agreements language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select * into a from public.agent_operator_agreements where id = p_agreement for update;
  if not found or not app_private.has_agent_permission_company_side(a.company_id) then raise exception 'agreement not found' using errcode = 'P0002'; end if;
  return a;
end $$;
create function app_private.has_agent_permission_company_side(p_company uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select app_private.has_permission(p_company, 'agents.write') and app_private.is_company_active(p_company)
$$;
revoke all on function app_private.agreement_for_company_write(uuid), app_private.has_agent_permission_company_side(uuid) from public, anon;

-- ---------- MALAKY side ----------
create function public.admin_propose_agreement(p_agent uuid, p_company uuid, p_base numeric, p_min numeric, p_max numeric, p_modes text[], p_cycle text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform app_private.assert_platform(array['super_admin']);
  if not exists (select 1 from public.agents where id = p_agent and status = 'active') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  if not app_private.is_company_active(p_company) then raise exception 'company not found' using errcode = 'P0002'; end if;
  insert into public.agent_operator_agreements (agent_id, company_id, platform_base_rate, min_allowed_rate, max_allowed_rate, commission_rate, payment_modes, settlement_cycle, proposed_by)
  values (p_agent, p_company, p_base, p_min, p_max, p_base, p_modes, p_cycle, auth.uid()) returning id into v_id;   -- 23505 when an open agreement exists, 23514/23502 on bad input
  perform app_private.audit_platform(p_company, 'agent.agreement_proposed', 'agent_agreement', v_id, null, jsonb_build_object('agent_id', p_agent, 'base', p_base, 'min', p_min, 'max', p_max, 'modes', p_modes, 'cycle', p_cycle));
  return v_id;
end $$;

create function public.admin_set_agreement_limits(p_agreement uuid, p_base numeric, p_min numeric, p_max numeric, p_modes text[], p_cycle text) returns void
language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  perform app_private.assert_platform(array['super_admin']);
  select * into a from public.agent_operator_agreements where id = p_agreement for update;
  if not found then raise exception 'agreement not found' using errcode = 'P0002'; end if;
  if a.status in ('terminated','declined') then raise exception 'agreement is closed' using errcode = '23514'; end if;
  update public.agent_operator_agreements set platform_base_rate = p_base, min_allowed_rate = p_min, max_allowed_rate = p_max, payment_modes = p_modes, settlement_cycle = p_cycle,
         commission_rate = case when a.status = 'proposed' then p_base else a.commission_rate end where id = p_agreement;   -- 23514 if the current rate would fall outside [min, max]
  perform app_private.audit_platform(a.company_id, 'agent.agreement_limits_changed', 'agent_agreement', p_agreement,
    jsonb_build_object('base', a.platform_base_rate, 'min', a.min_allowed_rate, 'max', a.max_allowed_rate, 'modes', a.payment_modes, 'cycle', a.settlement_cycle),
    jsonb_build_object('base', p_base, 'min', p_min, 'max', p_max, 'modes', p_modes, 'cycle', p_cycle));
end $$;

create function public.admin_set_agreement_status(p_agreement uuid, p_status text) returns void language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  perform app_private.assert_platform(array['super_admin']);
  if p_status not in ('active','suspended','terminated') then raise exception 'invalid status' using errcode = '22023'; end if;
  select * into a from public.agent_operator_agreements where id = p_agreement for update;
  if not found then raise exception 'agreement not found' using errcode = 'P0002'; end if;
  if not (a.status = 'active' and p_status in ('suspended','terminated')
       or a.status = 'suspended' and ((p_status = 'active' and a.suspended_by = 'platform') or p_status = 'terminated')
       or a.status = 'proposed' and p_status = 'terminated') then raise exception 'status change not allowed' using errcode = '23514'; end if;
  update public.agent_operator_agreements set status = p_status, suspended_by = case when p_status = 'suspended' then 'platform' end where id = p_agreement;
  perform app_private.audit_platform(a.company_id, 'agent.agreement_status_changed', 'agent_agreement', p_agreement, jsonb_build_object('status', a.status), jsonb_build_object('status', p_status));
end $$;

-- ---------- company side ----------
-- accept (optionally with a final rate inside MALAKY's limits) or decline a proposal
create function public.company_respond_agreement(p_agreement uuid, p_accept boolean, p_rate numeric default null) returns void language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  a := app_private.agreement_for_company_write(p_agreement);
  if a.status <> 'proposed' then raise exception 'agreement is not waiting for an answer' using errcode = '23514'; end if;
  if p_accept then
    update public.agent_operator_agreements set status = 'active', commission_rate = coalesce(p_rate, a.platform_base_rate), accepted_by = auth.uid(), accepted_at = now() where id = p_agreement;   -- 23514 when outside [min, max]
    perform app_private.write_audit('company_user', a.company_id, 'agent.agreement_accepted', 'agent_agreement', p_agreement, jsonb_build_object('rate', coalesce(p_rate, a.platform_base_rate)));
  else
    update public.agent_operator_agreements set status = 'declined' where id = p_agreement;
    perform app_private.write_audit('company_user', a.company_id, 'agent.agreement_declined', 'agent_agreement', p_agreement, '{}'::jsonb);
  end if;
end $$;

create function public.company_set_agreement_rate(p_agreement uuid, p_rate numeric) returns void language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  a := app_private.agreement_for_company_write(p_agreement);
  if a.status not in ('active','suspended') then raise exception 'agreement is not open' using errcode = '23514'; end if;
  update public.agent_operator_agreements set commission_rate = p_rate where id = p_agreement;   -- 23514 when outside [min, max]
  perform app_private.write_audit('company_user', a.company_id, 'agent.agreement_rate_changed', 'agent_agreement', p_agreement, jsonb_build_object('before', a.commission_rate, 'after', p_rate));
end $$;

create function public.company_set_agreement_status(p_agreement uuid, p_status text) returns void language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  a := app_private.agreement_for_company_write(p_agreement);
  if p_status not in ('active','suspended','terminated') then raise exception 'invalid status' using errcode = '22023'; end if;
  if not (a.status = 'active' and p_status in ('suspended','terminated')
       or a.status = 'suspended' and ((p_status = 'active' and a.suspended_by = 'company') or p_status = 'terminated')) then raise exception 'status change not allowed' using errcode = '23514'; end if;
  update public.agent_operator_agreements set status = p_status, suspended_by = case when p_status = 'suspended' then 'company' end where id = p_agreement;
  perform app_private.write_audit('company_user', a.company_id, 'agent.agreement_status_changed', 'agent_agreement', p_agreement, jsonb_build_object('before', a.status, 'after', p_status));
end $$;

create function public.company_set_agreement_routes(p_agreement uuid, p_route_ids uuid[]) returns void language plpgsql security definer set search_path = '' as $$
declare a public.agent_operator_agreements%rowtype;
begin
  a := app_private.agreement_for_company_write(p_agreement);
  if a.status in ('terminated','declined') then raise exception 'agreement is closed' using errcode = '23514'; end if;
  if exists (select 1 from unnest(coalesce(p_route_ids, '{}')) r where not exists (select 1 from public.routes x where x.id = r and x.company_id = a.company_id)) then
    raise exception 'route not found' using errcode = 'P0002'; end if;
  delete from public.agent_agreement_routes where agreement_id = p_agreement;
  insert into public.agent_agreement_routes (agreement_id, route_id, company_id) select distinct p_agreement, r, a.company_id from unnest(coalesce(p_route_ids, '{}')) r;
  perform app_private.write_audit('company_user', a.company_id, 'agent.agreement_routes_set', 'agent_agreement', p_agreement, jsonb_build_object('routes', coalesce(cardinality(p_route_ids), 0)));
end $$;

-- lists with the other side's name (neither side can read the other's table)
create function public.company_agent_agreements() returns table (id uuid, agent_id uuid, agent_name text, agent_phone text, status text, base_rate numeric, min_rate numeric, max_rate numeric,
  commission_rate numeric, payment_modes text[], settlement_cycle text, route_ids uuid[], created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select a.id, a.agent_id, g.name, g.phone, a.status, a.platform_base_rate, a.min_allowed_rate, a.max_allowed_rate, a.commission_rate, a.payment_modes, a.settlement_cycle,
         coalesce((select array_agg(r.route_id) from public.agent_agreement_routes r where r.agreement_id = a.id), '{}'::uuid[]), a.created_at
    from public.agent_operator_agreements a join public.agents g on g.id = a.agent_id
   where a.company_id in (select c from app_private.current_company_ids() c) and app_private.has_permission(a.company_id, 'agents.read')
   order by a.created_at desc
$$;
create function public.agent_my_agreements(p_agent uuid) returns table (id uuid, company_id uuid, company_name text, status text, commission_rate numeric, payment_modes text[], settlement_cycle text, route_count int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.dashboard.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select a.id, a.company_id, c.name, a.status, a.commission_rate, a.payment_modes, a.settlement_cycle,
                      (select count(*)::int from public.agent_agreement_routes r where r.agreement_id = a.id)
                 from public.agent_operator_agreements a join public.companies c on c.id = a.company_id where a.agent_id = p_agent order by a.created_at desc;
end $$;

revoke all on function public.admin_propose_agreement(uuid, uuid, numeric, numeric, numeric, text[], text), public.admin_set_agreement_limits(uuid, numeric, numeric, numeric, text[], text),
  public.admin_set_agreement_status(uuid, text), public.company_respond_agreement(uuid, boolean, numeric), public.company_set_agreement_rate(uuid, numeric),
  public.company_set_agreement_status(uuid, text), public.company_set_agreement_routes(uuid, uuid[]), public.company_agent_agreements(), public.agent_my_agreements(uuid) from public, anon;
grant execute on function public.admin_propose_agreement(uuid, uuid, numeric, numeric, numeric, text[], text), public.admin_set_agreement_limits(uuid, numeric, numeric, numeric, text[], text),
  public.admin_set_agreement_status(uuid, text), public.company_respond_agreement(uuid, boolean, numeric), public.company_set_agreement_rate(uuid, numeric),
  public.company_set_agreement_status(uuid, text), public.company_set_agreement_routes(uuid, uuid[]), public.company_agent_agreements(), public.agent_my_agreements(uuid) to authenticated;
