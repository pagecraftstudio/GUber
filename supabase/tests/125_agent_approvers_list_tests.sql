-- 125: approver list (0136). Requires 01 fixtures + 0131 + 0136.
select t.as_admin();
delete from t.results where name like 's125: %';
select t.as_user(t.u(1));
select public.admin_set_platform_approver(t.u(9), true);
select t.eq('s125: super admin lists active platform users', (select count(*) >= 3 from public.admin_platform_approvers()), true);
select t.eq('s125: flag shows', (select can_decide from public.admin_platform_approvers() where user_id = t.u(9)), true);
select t.as_user(t.u(9));
select t.raises('s125: support cannot list', $$select * from public.admin_platform_approvers()$$, '42501');
select t.as_user(t.u(2));
select t.raises('s125: company owner cannot list', $$select * from public.admin_platform_approvers()$$, '42501');
