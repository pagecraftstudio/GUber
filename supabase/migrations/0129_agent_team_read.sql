-- 0129: MASAR Agents: the agent's team list. profiles is readable only by its owner, company colleagues and platform staff, so an agent
-- owner could not see the email or name of their own staff through a join. This function returns exactly the fields the Team page needs,
-- only to a member holding agent.users.manage of THAT agent (the agent is checked in Postgres; the caller's id comes from auth.uid()).
-- ROLLBACK: drop function public.agent_team(uuid);
set search_path = public, extensions;

create function public.agent_team(p_agent uuid)
returns table (id uuid, email text, full_name text, role text, status text, branch_ids uuid[])
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.users.manage') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query
    select au.id, p.email::text, p.full_name, au.role, au.status,
           coalesce((select array_agg(ub.branch_id order by ub.branch_id) from public.agent_user_branches ub where ub.agent_user_id = au.id), '{}'::uuid[])
      from public.agent_users au join public.profiles p on p.id = au.user_id
     where au.agent_id = p_agent order by au.created_at, au.id;
end $$;
revoke all on function public.agent_team(uuid) from public, anon;
grant execute on function public.agent_team(uuid) to authenticated;
