-- 92: staff Google sign-in, phase 1 (0099). Own row only, no direct writes, never for platform users, only for company accounts, audited once per change.
select t.as_admin();
delete from t.results where name like 's92: %';
insert into auth.users (id, email) values (t.u(9290), 'customer9290@test.dev');
select t.eq('s92: customer fixture has a profile', (select count(*) from public.profiles where id = t.u(9290)), 1::bigint);

-- owner of company A turns it on
select t.as_user(t.u(2));
select t.eq('s92: staff owner can switch it on', (public.set_my_google_sign_in(true))->>'enabled', 'true');
select t.eq('s92: the owner reads their own row', (select google_enabled from public.staff_sign_in_methods where user_id = t.u(2)), true);
select t.eq('s92: calling again changes nothing', (public.set_my_google_sign_in(true))->>'enabled', 'true');
select t.as_admin();
select t.eq('s92: one audit row for two identical calls',
  (select count(*) from public.audit_logs where action = 'auth.google_enabled' and entity_id = t.u(2) and company_id = t.u(101)), 1::bigint);

-- another company's owner cannot see or change that row
select t.as_user(t.u(7));
select t.eq('s92: owner B cannot read owner A''s row', (select count(*) from public.staff_sign_in_methods), 0::bigint);
select t.eq('s92: owner B has no row of their own until they choose', t.rows($$select 1 from public.staff_sign_in_methods$$), 0::bigint);
select t.raises('s92: direct insert is refused', $$insert into public.staff_sign_in_methods (user_id, google_enabled) values (t.u(7), true)$$, '42501');
select t.raises('s92: direct update is refused', $$update public.staff_sign_in_methods set google_enabled = false where user_id = t.u(2)$$, '42501');
select t.raises('s92: direct delete is refused', $$delete from public.staff_sign_in_methods where user_id = t.u(2)$$, '42501');
select t.as_admin();
select t.eq('s92: owner A''s flag survived', (select google_enabled from public.staff_sign_in_methods where user_id = t.u(2)), true);

-- switching off is audited once, and does not erase enabled_at
select t.as_user(t.u(2));
select t.eq('s92: switching off works', (public.set_my_google_sign_in(false))->>'enabled', 'false');
select t.as_admin();
select t.eq('s92: switching off is audited once', (select count(*) from public.audit_logs where action = 'auth.google_disabled' and entity_id = t.u(2)), 1::bigint);
select t.eq('s92: flag is now off', (select google_enabled from public.staff_sign_in_methods where user_id = t.u(2)), false);

-- every company role can use it (all roles, decided 2026-12-06): manager, ops, booking, driver
select t.as_user(t.u(3)); select t.eq('s92: manager can switch it on', (public.set_my_google_sign_in(true))->>'enabled', 'true');
select t.as_user(t.u(4)); select t.eq('s92: operations can switch it on', (public.set_my_google_sign_in(true))->>'enabled', 'true');
select t.as_user(t.u(5)); select t.eq('s92: booking staff can switch it on', (public.set_my_google_sign_in(true))->>'enabled', 'true');
select t.as_user(t.u(6)); select t.eq('s92: driver can switch it on', (public.set_my_google_sign_in(true))->>'enabled', 'true');

-- never for platform users, customers, signed-out callers, or a null value
select t.as_user(t.u(1)); select t.raises('s92: platform super admin is refused', $$select public.set_my_google_sign_in(true)$$, '42501');
select t.as_user(t.u(9)); select t.raises('s92: platform support is refused', $$select public.set_my_google_sign_in(true)$$, '42501');
select t.as_user(t.u(9290)); select t.raises('s92: a customer (no company) is refused', $$select public.set_my_google_sign_in(true)$$, '42501');
select t.as_anon(); select t.raises('s92: signed-out caller cannot execute it', $$select public.set_my_google_sign_in(true)$$, '42501');
select t.as_user(t.u(2)); select t.raises('s92: null value is refused', $$select public.set_my_google_sign_in(null)$$, '22023');
select t.as_admin();
select t.eq('s92: refused callers left no row', (select count(*) from public.staff_sign_in_methods where user_id in (t.u(1), t.u(9), t.u(9290))), 0::bigint);

-- a suspended membership no longer counts as staff
update public.company_users set status = 'suspended' where user_id = t.u(5);
select t.as_user(t.u(5)); select t.raises('s92: a suspended member is refused', $$select public.set_my_google_sign_in(false)$$, '42501');
select t.as_admin();
update public.company_users set status = 'active' where user_id = t.u(5);
select t.eq('s92: function pins search_path', (select count(*) from pg_proc where proname = 'set_my_google_sign_in' and proconfig::text like '%search_path%'), 1::bigint);
