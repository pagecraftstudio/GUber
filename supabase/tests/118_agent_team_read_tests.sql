-- 118: agent_team (0129). Requires 01 fixtures + 0128 + 0129.
select t.as_admin();
delete from t.results where name like 's118: %';
insert into auth.users (id, email) values (t.u(118001), 's118owner@test.dev'), (t.u(118002), 's118sales@test.dev'), (t.u(118003), 's118other@test.dev');
select t.as_user(t.u(1));
create temp table s118 as select public.admin_create_agent('S118 A', 's118owner@test.dev') a1, public.admin_create_agent('S118 B', 's118other@test.dev') a2;
grant all on s118 to authenticated;
select public.admin_set_agent_status(a1, 'active') from s118; select public.admin_set_agent_status(a2, 'active') from s118;
select t.as_user(t.u(118001));
select public.agent_add_user((select a1 from s118), 's118sales@test.dev', 'sales_agent');
select t.eq('s118: owner sees both staff with email and name', (select count(*) from public.agent_team((select a1 from s118)) where email like 's118%' and full_name is not null), 2::bigint);
select t.raises('s118: not another agent''s team', $$select * from public.agent_team((select a2 from s118))$$, 'P0002');
select t.as_user(t.u(118002));
select t.raises('s118: sales agent has no team access', $$select * from public.agent_team((select a1 from s118))$$, 'P0002');
select t.as_user(t.u(2));
select t.raises('s118: company owner has no team access', $$select * from public.agent_team((select a1 from s118))$$, 'P0002');
select t.as_anon();
select t.raises('s118: anon cannot call', $$select * from public.agent_team((select a1 from s118))$$, '42501');
