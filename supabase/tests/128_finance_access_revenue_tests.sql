-- 128: finance access + revenue rollup (0139). Requires 01 fixtures and 0138. A = professional (finance on), B = starter (finance off).
select t.as_admin();
create table if not exists t.ids (name text primary key, id uuid);
alter table t.ids disable row level security;
grant all on t.ids to anon, authenticated;
delete from t.results where name like '128: %';
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(128001), t.u(101), t.u(201), t.u(225), t.u(234), now() + interval '430 day', now() + interval '430 day 2 hours', 40, 10, 'scheduled') on conflict do nothing;

-- plan flag
select t.eq('128: professional has finance', (select bool_value::text from plan_entitlements pe join plans p on p.id = pe.plan_id where p.code = 'professional' and pe.key = 'feature_finance'), 'true');
select t.eq('128: starter has no finance row', (select count(*)::text from plan_entitlements pe join plans p on p.id = pe.plan_id where p.code = 'starter' and pe.key = 'feature_finance'), '0');

-- roles and permissions as data
select t.eq('128: owner has all four finance permissions', (select count(*)::text from role_permissions rp join roles r on r.id = rp.role_id join permissions p on p.id = rp.permission_id where r.key = 'owner' and p.module = 'finance'), '4');
select t.eq('128: manager has read/write/export but not close', (select string_agg(p.key, ',' order by p.key) from role_permissions rp join roles r on r.id = rp.role_id join permissions p on p.id = rp.permission_id where r.key = 'manager' and p.module = 'finance'), 'finance.export,finance.read,finance.write');
select t.eq('128: accountant has all four and no write on operations', (select count(*) filter (where p.module = 'finance')::text || '/' || count(*) filter (where p.key like '%.write')::text from role_permissions rp join roles r on r.id = rp.role_id join permissions p on p.id = rp.permission_id where r.key = 'accountant'), '4/1');
select t.eq('128: booking, operations and driver have none', (select count(*)::text from role_permissions rp join roles r on r.id = rp.role_id join permissions p on p.id = rp.permission_id where r.key in ('booking', 'operations', 'driver') and p.module = 'finance'), '0');

-- a booking with money: 100 in, 40 back
select t.as_user(t.u(5));
select public.create_booking(t.u(128001), 'Fin Fay', '+201000128001', 3, p_idempotency_key => 'fin-1');
select t.as_admin();
insert into t.ids select 'f128_b', id from bookings where customer_id = (select id from customers where phone = '+201000128001' and company_id = t.u(101));
select t.as_user(t.u(5));
select public.set_booking_amount_paid((select id from t.ids where name = 'f128_b'), 120);
select public.set_booking_amount_paid((select id from t.ids where name = 'f128_b'), 80);

-- access matrix
select t.as_user(t.u(2));
select t.eq('128: owner A: my_finance_access = all four', (select can_read::text || can_write::text || can_close::text || can_export::text from my_finance_access() where company_id = t.u(101)), 'truetruetruetrue');
select t.eq('128: owner A: today''s booking revenue = today''s ledger net (Cairo day)', (select coalesce(sum(amount), 0)::text from finance_revenue(current_date - 2, current_date + 2) where company_id = t.u(101) and source = 'booking' and day = (now() at time zone 'Africa/Cairo')::date), (select coalesce(sum(case when kind = 'refund' then -amount else amount end), 0)::text from booking_payments where company_id = t.u(101) and (paid_at at time zone 'Africa/Cairo')::date = (now() at time zone 'Africa/Cairo')::date));
select t.as_user(t.u(3));
select t.eq('128: manager A: read yes, close no', (select can_read::text || can_close::text from my_finance_access() where company_id = t.u(101)), 'truefalse');
select t.as_user(t.u(5));
select t.eq('128: booking staff has no finance access row', (select count(*)::text from my_finance_access()), '0');
select t.raises('128: booking staff cannot read revenue', $$select * from finance_revenue(current_date - 1, current_date)$$, '42501');
select t.as_user(t.u(4));
select t.raises('128: operations cannot read revenue', $$select * from finance_revenue(current_date - 1, current_date)$$, '42501');
select t.as_user(t.u(6));
select t.raises('128: driver cannot read revenue', $$select * from finance_revenue(current_date - 1, current_date)$$, '42501');

-- plan gate: owner of B has the permission; the feature comes from B's live plan (earlier suites may have moved B, so set it explicitly)
select t.as_admin();
create temp table f128_plan as select plan_id, (select bool_value from plan_entitlements e where e.plan_id = s.plan_id and e.key = 'feature_finance') was
  from subscriptions s where company_id = t.u(102) and status in ('trialing','active','past_due') and current_period_end > now() limit 1;
delete from plan_entitlements where key = 'feature_finance' and plan_id = (select plan_id from f128_plan);
select t.as_user(t.u(7));
select t.raises('128: owner of a company on a plan without finance is refused', $$select * from finance_revenue(current_date - 1, current_date)$$, '42501');
select t.eq('128: and sees no finance access', (select count(*)::text from my_finance_access()), '0');
select t.as_admin();
insert into plan_entitlements (plan_id, key, bool_value) select plan_id, 'feature_finance', true from f128_plan;
select t.as_user(t.u(7));
select t.eq('128: once the plan has it, B owner reads, and only B', (select count(*) filter (where company_id <> t.u(102))::text from finance_revenue(current_date - 30, current_date + 2)), '0');
select t.eq('128: B owner has access rows for B only', (select count(*) filter (where company_id = t.u(102))::text || '/' || count(*)::text from my_finance_access()), '1/1');
select t.as_admin();
delete from plan_entitlements where key = 'feature_finance' and plan_id = (select plan_id from f128_plan);
insert into plan_entitlements (plan_id, key, bool_value) select plan_id, 'feature_finance', was from f128_plan where was is not null;

-- accountant role: swap booking staff u5 to accountant for a moment
update company_users set role_id = (select id from roles where key = 'accountant') where company_id = t.u(101) and user_id = t.u(5);
select t.as_user(t.u(5));
select t.eq('128: accountant A: all four', (select can_read::text || can_write::text || can_close::text || can_export::text from my_finance_access()), 'truetruetruetrue');
select t.eq('128: accountant reads the same revenue as the owner', (select sum(amount)::text from finance_revenue(current_date - 30, current_date + 2) where source = 'booking'), (select sum(case when kind = 'refund' then -amount else amount end)::text from booking_payments where company_id = t.u(101)));
select t.as_admin();
update company_users set role_id = (select id from roles where key = 'booking') where company_id = t.u(101) and user_id = t.u(5);

-- reconciliation with the source tables (all sources run; amounts equal the direct sums)
select t.as_user(t.u(2));
create temp table f128 as select source, sum(amount) amt from finance_revenue(current_date - 30, current_date + 2) group by source;
grant all on f128 to authenticated;
select t.as_admin();
select t.eq('128: booking total = ledger total', (select coalesce(amt, 0)::text from f128 where source = 'booking' union all select '0' limit 1), (select coalesce(sum(case when kind = 'refund' then -amount else amount end), 0)::text from booking_payments where company_id = t.u(101) and status = 'succeeded' and paid_at >= now() - interval '29 days'));
select t.eq('128: subscription total = paid subscriptions', coalesce((select amt::text from f128 where source = 'subscription'), '0'), (select coalesce(sum(price), 0)::text from route_subscriptions where company_id = t.u(101) and paid_at is not null and price > 0 and paid_at >= now() - interval '29 days'));
select t.eq('128: agent total = collected payments', coalesce((select amt::text from f128 where source = 'agent'), '0'), (select coalesce(sum(amount), 0)::text from agent_payment_records where company_id = t.u(101) and collected_at >= now() - interval '29 days'));
select t.eq('128: shuttle total = collect minus void', coalesce((select amt::text from f128 where source = 'shuttle'), '0'), (select coalesce(sum(case when kind = 'void' then -amount else amount end), 0)::text from shuttle_payments where company_id = t.u(101) and collected_at >= now() - interval '29 days'));
select t.eq('128: commission is a negative line', coalesce((select amt::text from f128 where source = 'agent_commission'), '0'), (select (-coalesce(sum(commission_amount), 0))::text from agent_commission_entries where company_id = t.u(101) and status = 'earned' and created_at >= now() - interval '29 days'));

-- input guards, anon
select t.as_user(t.u(2));
select t.raises('128: reversed range refused', $$select * from finance_revenue(current_date, current_date - 1)$$, '22023');
select t.raises('128: range over 366 days refused', $$select * from finance_revenue(current_date - 400, current_date)$$, '22023');
select t.raises('128: null range refused', $$select * from finance_revenue(null, current_date)$$, '22023');
select t.as_anon();
select t.raises('128: anon cannot call finance_revenue', $$select * from finance_revenue(current_date - 1, current_date)$$, '42501');
select t.raises('128: anon cannot call my_finance_access', $$select * from my_finance_access()$$, '42501');
select t.as_user(t.u(2));
select t.raises('128: helper functions are not callable by clients', $$select app_private.has_feature(null, 'feature_finance')$$, '42501');
