-- 117: agent foundation (0128). Requires 01 fixtures + 0128.
select t.as_admin();
delete from t.results where name like 's117: %';
insert into auth.users (id, email) values (t.u(117001), 's117owner@test.dev'), (t.u(117002), 's117sales@test.dev'), (t.u(117003), 's117other@test.dev'),
  (t.u(117004), 's117new@test.dev'), (t.u(117005), 's117owner2@test.dev'), (t.u(117006), 's117acct@test.dev'), (t.u(117007), 's117plat@test.dev');
insert into platform_users (user_id, role) values (t.u(117007), 'support');

-- platform creates two agents
select t.as_user(t.u(1));
create temp table s117 as select public.admin_create_agent('S117 Tama', 's117owner@test.dev', 'Tama Travel LLC', '+201000117001') as a1,
                                 public.admin_create_agent('S117 Other', 's117other@test.dev') as a2;
grant all on s117 to authenticated;
select t.eq('s117: new agent starts pending', (select status from agents where id = (select a1 from s117)), 'pending');
select t.eq('s117: owner row created', (select role from agent_users where agent_id = (select a1 from s117) and user_id = t.u(117001)), 'owner');
select t.raises('s117: unknown owner account', $$select public.admin_create_agent('x', 'nobody@test.dev')$$, 'P0002');
select t.raises('s117: platform account cannot own an agent', $$select public.admin_create_agent('x', (select email::text from profiles where id = t.u(1)))$$, '23514');

-- support (not super_admin) cannot manage
select t.as_user(t.u(9));
select t.raises('s117: support cannot create agents', $$select public.admin_create_agent('x', 's117new@test.dev')$$, '42501');
select t.eq('s117: support can read agents', (select count(*) from agents where name like 'S117%'), 2::bigint);

-- pending agent: owner has no access yet
select t.as_user(t.u(117001));
select t.eq('s117: pending agent is invisible to its owner', (select count(*) from agents), 0::bigint);
select t.raises('s117: pending agent cannot write', $$select public.agent_save_branch((select a1 from s117), null, 'B')$$, 'P0002');
select t.eq('s117: agent_me empty while pending', public.agent_me(), '[]'::jsonb);

-- status machine
select t.as_user(t.u(1));
select t.raises('s117: bad status', $$select public.admin_set_agent_status((select a1 from s117), 'pending')$$, '22023');
select t.passes('s117: approve', $$select public.admin_set_agent_status((select a1 from s117), 'active')$$);
select t.passes('s117: approve other', $$select public.admin_set_agent_status((select a2 from s117), 'active')$$);

-- owner works
select t.as_user(t.u(117001));
select t.eq('s117: owner sees own agent only', (select count(*) from agents), 1::bigint);
select t.eq('s117: agent_me lists 12 permissions for owner', (select jsonb_array_length(public.agent_me() -> 0 -> 'permissions')), 12);
create temp table s117b as select public.agent_save_branch((select a1 from s117), null, 'Tama office', 'Main st', 'Tama', 'Sohag', '+201000117100') as b1,
                                  public.agent_save_branch((select a1 from s117), null, 'Second desk') as b2;
grant all on s117b to authenticated;
select t.eq('s117: two branches', (select count(*) from agent_branches), 2::bigint);
select t.passes('s117: owner adds sales agent', $$select public.agent_add_user((select a1 from s117), 's117sales@test.dev', 'sales_agent')$$);
select t.passes('s117: owner adds accountant', $$select public.agent_add_user((select a1 from s117), 's117acct@test.dev', 'accountant')$$);
select t.raises('s117: duplicate member', $$select public.agent_add_user((select a1 from s117), 's117sales@test.dev', 'manager')$$, '23505');
select t.raises('s117: unknown account', $$select public.agent_add_user((select a1 from s117), 'ghost@test.dev', 'manager')$$, 'P0002');
select t.raises('s117: bad role', $$select public.agent_add_user((select a1 from s117), 's117new@test.dev', 'god')$$, '22023');
select t.raises('s117: platform user cannot join', $$select public.agent_add_user((select a1 from s117), 's117plat@test.dev', 'manager')$$, '23514');
select t.raises('s117: last owner cannot be demoted', $$select public.agent_set_user((select a1 from s117), (select id from agent_users where user_id = t.u(117001)), 'manager', 'active')$$, '23514');
select t.raises('s117: last owner cannot be disabled', $$select public.agent_set_user((select a1 from s117), (select id from agent_users where user_id = t.u(117001)), 'owner', 'disabled')$$, '23514');
select t.passes('s117: assign sales agent to branch 1', $$select public.agent_set_user_branches((select a1 from s117), (select id from agent_users where user_id = t.u(117002)), array[(select b1 from s117b)])$$);
select t.raises('s117: branch of another agent refused', $$select public.agent_set_user_branches((select a1 from s117), (select id from agent_users where user_id = t.u(117002)), array[gen_random_uuid()])$$, 'P0002');

-- sales agent: scoped
select t.as_user(t.u(117002));
select t.eq('s117: sales agent sees only the assigned branch', (select count(*) from agent_branches), 1::bigint);
select t.eq('s117: sales agent sees only own staff row', (select count(*) from agent_users), 1::bigint);
select t.raises('s117: sales agent cannot manage branches', $$select public.agent_save_branch((select a1 from s117), null, 'Hack')$$, 'P0002');
select t.raises('s117: sales agent cannot add users', $$select public.agent_add_user((select a1 from s117), 's117new@test.dev', 'owner')$$, 'P0002');
select t.eq('s117: sales agent has 6 permissions', (select jsonb_array_length(public.agent_me() -> 0 -> 'permissions')), 6);
select t.raises('s117: no direct insert into agents', $$insert into agents (name) values ('x')$$);
select t.raises('s117: no direct update of own role', $$update agent_users set role = 'owner' where user_id = auth.uid()$$, '42501');

-- accountant: reads, no branch scope rows -> no branches
select t.as_user(t.u(117006));
select t.eq('s117: accountant without branch assignment sees no branch', (select count(*) from agent_branches), 0::bigint);
select t.eq('s117: accountant has wallet.read, not bookings.create', (select (p ? 'agent.wallet.read')::text || '/' || (p ? 'agent.bookings.create')::text from (select public.agent_me() -> 0 -> 'permissions' p) q), 'true/false');

-- cross-agent isolation
select t.as_user(t.u(117003));
select t.eq('s117: other agent sees only itself', (select count(*) from agents), 1::bigint);
select t.eq('s117: other agent sees no foreign branches', (select count(*) from agent_branches), 0::bigint);
select t.eq('s117: other agent sees no foreign staff', (select count(*) from agent_users where agent_id = (select a1 from s117)), 0::bigint);
select t.raises('s117: other agent cannot write into a foreign agent', $$select public.agent_save_branch((select a1 from s117), null, 'Hack')$$, 'P0002');
select t.raises('s117: other agent cannot touch a foreign staff row', $$select public.agent_set_user((select a1 from s117), (select id from agent_users limit 1), 'owner', 'active')$$, 'P0002');

-- a company user (not an agent member) sees nothing and company users are not agent users
select t.as_user(t.u(2));
select t.eq('s117: company owner sees no agents', (select count(*) from agents), 0::bigint);
select t.eq('s117: company owner sees no agent branches', (select count(*) from agent_branches), 0::bigint);
select t.as_user(t.u(117001));
select t.eq('s117: agent owner is not a company member (no company data)', (select count(*) from bookings), 0::bigint);

-- only an owner changes owners; second owner then allows demoting the first
select t.passes('s117: owner promotes sales agent to manager', $$select public.agent_set_user((select a1 from s117), (select id from agent_users where user_id = t.u(117002)), 'manager', 'active')$$);
select t.passes('s117: owner adds second owner', $$select public.agent_add_user((select a1 from s117), 's117owner2@test.dev', 'owner')$$);
select t.passes('s117: first owner can step down once another exists', $$select public.agent_set_user((select a1 from s117), (select id from agent_users where user_id = t.u(117001)), 'manager', 'active')$$);
select t.as_user(t.u(117002));
select t.raises('s117: manager cannot manage users (no permission)', $$select public.agent_add_user((select a1 from s117), 's117new@test.dev', 'sales_agent')$$, 'P0002');

-- suspended agent loses access at once
select t.as_user(t.u(1));
select t.passes('s117: suspend', $$select public.admin_set_agent_status((select a1 from s117), 'suspended', 'test')$$);
select t.as_user(t.u(117005));
select t.eq('s117: suspended agent invisible to owner', (select count(*) from agents), 0::bigint);
select t.raises('s117: suspended agent cannot write', $$select public.agent_save_branch((select a1 from s117), null, 'B')$$, 'P0002');
select t.as_user(t.u(1));
select t.passes('s117: terminate', $$select public.admin_set_agent_status((select a1 from s117), 'terminated')$$);
select t.raises('s117: terminated is final', $$select public.admin_set_agent_status((select a1 from s117), 'active')$$, '23514');

-- audit written
select t.as_admin();
select t.eq('s117: audit rows for agent actions', (select count(*) >= 8 from audit_logs where action like 'agent.%' and created_at > now() - interval '5 minutes'), true);
select t.eq('s117: agent actions recorded as agent_user', (select count(*) > 0 from audit_logs where actor_type = 'agent_user' and action = 'agent.branch_created'), true);
