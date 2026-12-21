-- 0128: MASAR Agents, phase 1: the agent foundation (agents, branches, staff, role permissions). Nothing here touches bookings, trips or tickets.
-- WHAT: agents, agent_branches, agent_users, agent_user_branches + app_private.agent_role_permissions (role -> permission, extensible by insert);
--   helpers current_agent_ids / has_agent_permission / agent_branch_ok; RLS = select only (all writes go through the RPCs below);
--   platform RPCs (super_admin): admin_create_agent, admin_set_agent_status; agent RPCs: agent_me, agent_save_branch, agent_add_user, agent_set_user,
--   agent_set_user_branches; audit_logs.actor_type gains 'agent_user'.
-- DESIGN: an agent is NOT a company and agent users are NOT company members (no row in company_users, so has_permission() never says yes for them).
--   The client never sends an authority id that is trusted: every RPC derives the agent from auth.uid() and checks the permission itself.
--   Staff are added by the email of an EXISTING account (an invite flow for new accounts comes with the portal).
--   Platform approval permission names from the plan (platform.agents.*) map to the existing platform roles: super_admin manages, support reads.
-- ROLLBACK: drop function public.admin_create_agent(...), admin_set_agent_status(...), agent_me(), agent_save_branch(...), agent_add_user(...), agent_set_user(...),
--   agent_set_user_branches(...); drop function app_private.has_agent_permission(uuid,text), app_private.agent_branch_ok(uuid,uuid), app_private.current_agent_ids();
--   drop table public.agent_user_branches, public.agent_users, public.agent_branches, public.agents, app_private.agent_role_permissions;
--   alter table public.audit_logs drop constraint audit_logs_actor_type_check, add constraint audit_logs_actor_type_check check (actor_type in ('platform_user','company_user','customer','system'));
set search_path = public, extensions;

alter table public.audit_logs drop constraint audit_logs_actor_type_check;
alter table public.audit_logs add constraint audit_logs_actor_type_check check (actor_type in ('platform_user','company_user','customer','system','agent_user'));

create table public.agents (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 1 and 120),
  legal_name text check (legal_name is null or length(legal_name) <= 200),
  phone text check (phone is null or length(phone) <= 30),
  email citext check (email is null or length(email) <= 200),
  status text not null default 'pending' check (status in ('pending','active','suspended','terminated')),
  business_type text check (business_type is null or length(business_type) <= 60),
  tax_number text check (tax_number is null or length(tax_number) <= 40),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.agent_branches (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.agents(id) on delete restrict,
  name text not null check (length(trim(name)) between 1 and 120),
  address text check (address is null or length(address) <= 300),
  city text check (city is null or length(city) <= 80),
  governorate text check (governorate is null or length(governorate) <= 80),
  phone text check (phone is null or length(phone) <= 30),
  status text not null default 'active' check (status in ('active','inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (agent_id, id)
);
create index agent_branches_agent_idx on public.agent_branches(agent_id);

create table public.agent_users (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.agents(id) on delete restrict,
  user_id uuid not null references public.profiles(id) on delete restrict,
  role text not null check (role in ('owner','manager','sales_agent','accountant')),
  status text not null default 'active' check (status in ('active','disabled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (agent_id, id),
  unique (agent_id, user_id)
);
create index agent_users_user_idx on public.agent_users(user_id) where status = 'active';

create table public.agent_user_branches (
  agent_id uuid not null,
  agent_user_id uuid not null,
  branch_id uuid not null,
  primary key (agent_user_id, branch_id),
  foreign key (agent_id, agent_user_id) references public.agent_users(agent_id, id) on delete cascade,
  foreign key (agent_id, branch_id) references public.agent_branches(agent_id, id) on delete cascade
);

create trigger set_updated_at before update on public.agents for each row execute function app_private.set_updated_at();
create trigger set_updated_at before update on public.agent_branches for each row execute function app_private.set_updated_at();
create trigger set_updated_at before update on public.agent_users for each row execute function app_private.set_updated_at();

-- role -> permission. A new permission or role is a row here, not a code change.
create table app_private.agent_role_permissions (role text not null, permission text not null, primary key (role, permission));
insert into app_private.agent_role_permissions (role, permission)
select r.role, p from (values ('owner'), ('manager'), ('sales_agent'), ('accountant')) r(role)
 cross join unnest(array['agent.dashboard.read','agent.trips.read','agent.bookings.create','agent.bookings.read','agent.bookings.cancel','agent.tickets.read',
   'agent.collections.create','agent.wallet.read','agent.reports.read','agent.branches.manage','agent.users.manage','agent.settlements.read']) p
 where r.role = 'owner'
    or (r.role = 'manager' and p <> 'agent.users.manage')
    or (r.role = 'sales_agent' and p in ('agent.dashboard.read','agent.trips.read','agent.bookings.create','agent.bookings.read','agent.tickets.read','agent.collections.create'))
    or (r.role = 'accountant' and p in ('agent.dashboard.read','agent.bookings.read','agent.wallet.read','agent.reports.read','agent.settlements.read'));
revoke all on app_private.agent_role_permissions from public, anon, authenticated;

-- ---------- helpers ----------
create function app_private.current_agent_ids() returns setof uuid language sql stable security definer set search_path = '' as $$
  select au.agent_id from public.agent_users au join public.agents a on a.id = au.agent_id join public.profiles p on p.id = au.user_id
   where au.user_id = auth.uid() and au.status = 'active' and p.is_active and a.status = 'active'
$$;
create function app_private.has_agent_permission(p_agent uuid, p_key text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.agent_users au join public.agents a on a.id = au.agent_id join public.profiles p on p.id = au.user_id
                   join app_private.agent_role_permissions rp on rp.role = au.role
                  where au.agent_id = p_agent and au.user_id = auth.uid() and au.status = 'active' and p.is_active and a.status = 'active' and rp.permission = p_key)
$$;
-- owners and managers work in every branch; sales agents and accountants only in the branches they are assigned to.
create function app_private.agent_branch_ok(p_agent uuid, p_branch uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.agent_users au join public.agents a on a.id = au.agent_id
                  where au.agent_id = p_agent and au.user_id = auth.uid() and au.status = 'active' and a.status = 'active'
                    and (au.role in ('owner','manager') or exists (select 1 from public.agent_user_branches ub where ub.agent_user_id = au.id and ub.branch_id = p_branch)))
$$;
revoke all on function app_private.current_agent_ids(), app_private.has_agent_permission(uuid, text), app_private.agent_branch_ok(uuid, uuid) from public, anon;
grant execute on function app_private.current_agent_ids(), app_private.has_agent_permission(uuid, text), app_private.agent_branch_ok(uuid, uuid) to authenticated;

-- ---------- RLS: select only ----------
alter table public.agents enable row level security;
alter table public.agent_branches enable row level security;
alter table public.agent_users enable row level security;
alter table public.agent_user_branches enable row level security;
grant select on public.agents, public.agent_branches, public.agent_users, public.agent_user_branches to authenticated;

create policy agent_select on public.agents for select to authenticated using (id in (select app_private.current_agent_ids()));
create policy platform_select on public.agents for select to authenticated using (app_private.is_platform_user());
create policy agent_select on public.agent_branches for select to authenticated using (app_private.agent_branch_ok(agent_id, id));
create policy platform_select on public.agent_branches for select to authenticated using (app_private.is_platform_user());
create policy agent_select on public.agent_users for select to authenticated
  using (user_id = auth.uid() or app_private.has_agent_permission(agent_id, 'agent.users.manage'));
create policy platform_select on public.agent_users for select to authenticated using (app_private.is_platform_user());
create policy agent_select on public.agent_user_branches for select to authenticated
  using (app_private.has_agent_permission(agent_id, 'agent.users.manage') or exists (select 1 from public.agent_users au where au.id = agent_user_id and au.user_id = auth.uid()));
create policy platform_select on public.agent_user_branches for select to authenticated using (app_private.is_platform_user());

-- ---------- platform RPCs ----------
create function public.admin_create_agent(p_name text, p_owner_email text, p_legal_name text default null, p_phone text default null, p_email text default null,
                                          p_business_type text default null, p_tax_number text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_owner uuid; v_id uuid;
begin
  perform app_private.assert_platform(array['super_admin']);
  select p.id into v_owner from public.profiles p where p.email = lower(trim(coalesce(p_owner_email, ''))) and p.is_active;
  if v_owner is null then raise exception 'owner account not found' using errcode = 'P0002'; end if;
  if exists (select 1 from public.platform_users pu where pu.user_id = v_owner) then raise exception 'a platform account cannot own an agent' using errcode = '23514'; end if;
  insert into public.agents (name, legal_name, phone, email, business_type, tax_number, created_by)
  values (trim(p_name), nullif(trim(p_legal_name), ''), nullif(trim(p_phone), ''), nullif(trim(p_email), ''), nullif(trim(p_business_type), ''), nullif(trim(p_tax_number), ''), auth.uid())
  returning id into v_id;
  insert into public.agent_users (agent_id, user_id, role) values (v_id, v_owner, 'owner');
  perform app_private.audit_platform(null, 'agent.created', 'agent', v_id, null, jsonb_build_object('name', trim(p_name), 'owner', v_owner));
  return v_id;
end $$;

create function public.admin_set_agent_status(p_agent uuid, p_status text, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_old text; v_ok boolean; v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  perform app_private.assert_platform(array['super_admin']);
  if p_status is null or p_status not in ('active','suspended','terminated') then raise exception 'invalid status' using errcode = '22023'; end if;
  if v_reason is not null and length(v_reason) > 500 then raise exception 'reason too long' using errcode = '22023'; end if;
  select status into v_old from public.agents where id = p_agent for update;
  if not found then raise exception 'agent not found' using errcode = 'P0002'; end if;
  v_ok := case v_old when 'pending' then p_status in ('active','terminated') when 'active' then p_status in ('suspended','terminated')
                     when 'suspended' then p_status in ('active','terminated') else false end;   -- terminated is final
  if not v_ok then raise exception 'status change not allowed' using errcode = '23514'; end if;
  update public.agents set status = p_status where id = p_agent;
  perform app_private.audit_platform(null, 'agent.status_changed', 'agent', p_agent, jsonb_build_object('status', v_old), jsonb_build_object('status', p_status, 'reason', v_reason));
end $$;

-- ---------- agent RPCs ----------
create function public.agent_me() returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('agent_id', a.id, 'name', a.name, 'role', au.role,
           'permissions', (select coalesce(jsonb_agg(rp.permission order by rp.permission), '[]'::jsonb) from app_private.agent_role_permissions rp where rp.role = au.role))), '[]'::jsonb)
    from public.agent_users au join public.agents a on a.id = au.agent_id
   where au.user_id = auth.uid() and au.status = 'active' and a.status = 'active'
$$;

create function public.agent_save_branch(p_agent uuid, p_branch uuid, p_name text, p_address text default null, p_city text default null,
                                         p_governorate text default null, p_phone text default null, p_status text default 'active')
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := p_branch;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.branches.manage') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  if p_status not in ('active','inactive') then raise exception 'invalid status' using errcode = '22023'; end if;
  if v_id is null then
    insert into public.agent_branches (agent_id, name, address, city, governorate, phone, status)
    values (p_agent, trim(p_name), nullif(trim(p_address), ''), nullif(trim(p_city), ''), nullif(trim(p_governorate), ''), nullif(trim(p_phone), ''), p_status) returning id into v_id;
    perform app_private.write_audit('agent_user', null, 'agent.branch_created', 'agent_branch', v_id, jsonb_build_object('agent_id', p_agent));
  else
    update public.agent_branches set name = trim(p_name), address = nullif(trim(p_address), ''), city = nullif(trim(p_city), ''), governorate = nullif(trim(p_governorate), ''),
           phone = nullif(trim(p_phone), ''), status = p_status where id = v_id and agent_id = p_agent;
    if not found then raise exception 'branch not found' using errcode = 'P0002'; end if;
    perform app_private.write_audit('agent_user', null, 'agent.branch_updated', 'agent_branch', v_id, jsonb_build_object('agent_id', p_agent));
  end if;
  return v_id;
end $$;

-- Only an owner can grant or change the owner role; the last active owner can never be removed or demoted.
create function public.agent_add_user(p_agent uuid, p_email text, p_role text) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid; v_id uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.users.manage') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  if p_role not in ('owner','manager','sales_agent','accountant') then raise exception 'invalid role' using errcode = '22023'; end if;
  select p.id into v_user from public.profiles p where p.email = lower(trim(coalesce(p_email, ''))) and p.is_active;
  if v_user is null then raise exception 'account not found' using errcode = 'P0002'; end if;
  if exists (select 1 from public.platform_users pu where pu.user_id = v_user) then raise exception 'a platform account cannot join an agent' using errcode = '23514'; end if;
  insert into public.agent_users (agent_id, user_id, role) values (p_agent, v_user, p_role) returning id into v_id;   -- unique (agent, user): 23505 if already there
  perform app_private.write_audit('agent_user', null, 'agent.user_added', 'agent_user', v_id, jsonb_build_object('agent_id', p_agent, 'role', p_role));
  return v_id;
end $$;

create function public.agent_set_user(p_agent uuid, p_agent_user uuid, p_role text, p_status text) returns void language plpgsql security definer set search_path = '' as $$
declare v_old public.agent_users%rowtype; v_caller_owner boolean;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.users.manage') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  if p_role not in ('owner','manager','sales_agent','accountant') or p_status not in ('active','disabled') then raise exception 'invalid input' using errcode = '22023'; end if;
  select * into v_old from public.agent_users where id = p_agent_user and agent_id = p_agent for update;
  if not found then raise exception 'user not found' using errcode = 'P0002'; end if;
  select exists (select 1 from public.agent_users where agent_id = p_agent and user_id = auth.uid() and role = 'owner' and status = 'active') into v_caller_owner;
  if (p_role = 'owner' or v_old.role = 'owner') and not v_caller_owner then raise exception 'only an owner can change owners' using errcode = '42501'; end if;
  if v_old.role = 'owner' and v_old.status = 'active' and (p_role <> 'owner' or p_status <> 'active')
     and not exists (select 1 from public.agent_users where agent_id = p_agent and role = 'owner' and status = 'active' and id <> p_agent_user) then
    raise exception 'an agent needs at least one active owner' using errcode = '23514';
  end if;
  update public.agent_users set role = p_role, status = p_status where id = p_agent_user;
  perform app_private.write_audit('agent_user', null, 'agent.user_changed', 'agent_user', p_agent_user,
    jsonb_build_object('agent_id', p_agent, 'before', jsonb_build_object('role', v_old.role, 'status', v_old.status), 'after', jsonb_build_object('role', p_role, 'status', p_status)));
end $$;

create function public.agent_set_user_branches(p_agent uuid, p_agent_user uuid, p_branch_ids uuid[]) returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.users.manage') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  perform 1 from public.agent_users where id = p_agent_user and agent_id = p_agent for update;
  if not found then raise exception 'user not found' using errcode = 'P0002'; end if;
  if exists (select 1 from unnest(coalesce(p_branch_ids, '{}')) b where not exists (select 1 from public.agent_branches ab where ab.id = b and ab.agent_id = p_agent)) then
    raise exception 'branch not found' using errcode = 'P0002'; end if;
  delete from public.agent_user_branches where agent_user_id = p_agent_user;
  insert into public.agent_user_branches (agent_id, agent_user_id, branch_id) select distinct p_agent, p_agent_user, b from unnest(coalesce(p_branch_ids, '{}')) b;
  perform app_private.write_audit('agent_user', null, 'agent.user_branches_set', 'agent_user', p_agent_user, jsonb_build_object('agent_id', p_agent, 'branches', coalesce(cardinality(p_branch_ids), 0)));
end $$;

revoke all on function public.admin_create_agent(text, text, text, text, text, text, text), public.admin_set_agent_status(uuid, text, text), public.agent_me(),
  public.agent_save_branch(uuid, uuid, text, text, text, text, text, text), public.agent_add_user(uuid, text, text), public.agent_set_user(uuid, uuid, text, text),
  public.agent_set_user_branches(uuid, uuid, uuid[]) from public, anon;
grant execute on function public.admin_create_agent(text, text, text, text, text, text, text), public.admin_set_agent_status(uuid, text, text), public.agent_me(),
  public.agent_save_branch(uuid, uuid, text, text, text, text, text, text), public.agent_add_user(uuid, text, text), public.agent_set_user(uuid, uuid, text, text),
  public.agent_set_user_branches(uuid, uuid, uuid[]) to authenticated;
