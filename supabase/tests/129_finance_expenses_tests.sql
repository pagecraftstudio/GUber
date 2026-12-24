-- 129: finance expenses (0140). A = professional (finance on). B's plan is set explicitly where it matters.
select t.as_admin();
delete from t.results where name like '129: %';
insert into t.ids select 'x129_cat', id from expense_categories where company_id = t.u(101) and code = 'fuel' on conflict do nothing;
insert into t.ids select 'x129_catb', id from expense_categories where company_id = t.u(102) and code = 'fuel' on conflict do nothing;

select t.eq('129: six default categories per company', (select count(*)::text from expense_categories where company_id = t.u(101)), '6');
select t.eq('129: B also seeded', (select count(*)::text from expense_categories where company_id = t.u(102)), '6');

-- add as owner, manager, accountant; refused for ops, booking, driver
select t.as_user(t.u(2));
select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 250.50, current_date, 'Total station', 'diesel', t.u(225), null, t.u(201), t.u(234));
select t.as_admin();
insert into t.ids select 'x129_e1', id from expenses where company_id = t.u(101) and vendor = 'Total station';
select t.eq('129: expense stored with company currency', (select currency::text from expenses where id = (select id from t.ids where name = 'x129_e1')), (select currency::text from company_settings where company_id = t.u(101)));
select t.as_user(t.u(3));
select t.passes('129: manager can add', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 10, current_date, null, null, null, null, null, null)$$);
select t.as_user(t.u(4));
select t.raises('129: operations cannot add', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 10, current_date, null, null, null, null, null, null)$$, '42501');
select t.raises('129: operations cannot read', $$select * from finance_expenses(current_date - 1, current_date)$$, '42501');
select t.as_user(t.u(5));
select t.raises('129: booking staff cannot add', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 10, current_date, null, null, null, null, null, null)$$, '42501');
select t.as_user(t.u(6));
select t.raises('129: driver cannot read', $$select * from finance_expenses(current_date - 1, current_date)$$, '42501');
select t.eq('129: driver sees no expense rows by RLS', (select count(*)::text from expenses), '0');

-- validation
select t.as_admin();
insert into t.ids select 'x129_busb', id from buses where company_id = t.u(102) limit 1;
select t.as_user(t.u(2));
select t.raises('129: zero amount refused', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 0, current_date, null, null, null, null, null, null)$$, '22023');
select t.raises('129: three decimals refused', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 1.234, current_date, null, null, null, null, null, null)$$, '22023');
select t.raises('129: far future date refused', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 5, current_date + 5, null, null, null, null, null, null)$$, '22023');
select t.raises('129: other company category refused', $$select public.finance_add_expense((select id from t.ids where name = 'x129_catb'), 5, current_date, null, null, null, null, null, null)$$, 'P0002');
select t.raises('129: cross-company bus link refused', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 5, current_date, null, null, (select id from t.ids where name = 'x129_busb'), null, null, null)$$, '23503');

-- isolation
select t.eq('129: owner reads own categories directly (RLS policy runs)', (select count(*)::text from expense_categories), '6');
select t.eq('129: owner reads own expenses directly', (select (count(*) > 0)::text from expenses), 'true');
select t.as_user(t.u(7));
select t.eq('129: B owner sees none of A expenses', (select count(*)::text from expenses where company_id = t.u(101)), '0');
select t.eq('129: B list only B', (select count(*)::text from finance_expenses(current_date - 5, current_date) where vendor = 'Total station'), '0');
select t.raises('129: B cannot void A expense', format($$select public.finance_void_expense(%L, 'not mine')$$, (select id from t.ids where name = 'x129_e1')), 'P0002');
select t.as_user(t.u(2));
select t.eq('129: A list shows the expense', (select count(*)::text from finance_expenses(current_date - 5, current_date) where vendor = 'Total station'), '1');

-- append-only, void once
select t.as_admin();
select t.raises('129: update blocked', $$update expenses set amount = 1$$, '23514');
select t.raises('129: delete blocked', $$delete from expenses$$, '23514');
select t.as_user(t.u(2));
select t.raises('129: void needs a reason', format($$select public.finance_void_expense(%L, 'x')$$, (select id from t.ids where name = 'x129_e1')), '22023');
select public.finance_void_expense((select id from t.ids where name = 'x129_e1'), 'entered twice');
select t.raises('129: void only once', format($$select public.finance_void_expense(%L, 'again please')$$, (select id from t.ids where name = 'x129_e1')), '23514');
select t.eq('129: voided flag in list', (select voided::text from finance_expenses(current_date - 5, current_date) where vendor = 'Total station'), 'true');
select t.as_admin();
select t.eq('129: net of voided expense is zero', (select sum(case when kind = 'reversal' then -amount else amount end)::text from expenses where company_id = t.u(101) and vendor = 'Total station' or reverses_id = (select id from t.ids where name = 'x129_e1')), '0.00');

-- categories
select t.as_user(t.u(2));
select t.passes('129: owner adds category', $$select public.finance_save_category(null, 'Cleaning', 'ACC-77', true)$$);
select t.raises('129: duplicate name refused', $$select public.finance_save_category(null, 'cleaning', null, true)$$, '23505');
select t.as_user(t.u(5));
select t.raises('129: booking cannot save category', $$select public.finance_save_category(null, 'Nope', null, true)$$, '42501');
select t.as_user(t.u(7));
select t.eq('129: B does not see A category', (select count(*)::text from expense_categories where name = 'Cleaning'), '0');

-- plan gate: B without finance feature is refused even as owner
select t.as_admin();
create temp table f129_plan as select ls.plan_id, (select bool_value from plan_entitlements e where e.plan_id = ls.plan_id and e.key = 'feature_finance') was from app_private.live_subscription(t.u(101)) ls;
grant all on f129_plan to authenticated;
delete from plan_entitlements where key = 'feature_finance' and plan_id = (select plan_id from f129_plan);
select t.as_user(t.u(2));
select t.raises('129: plan without finance refuses add', $$select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 5, current_date, null, null, null, null, null, null)$$, '42501');
select t.as_admin();
insert into plan_entitlements (plan_id, key, bool_value) select plan_id, 'feature_finance', was from f129_plan where was is not null;

-- receipts
select t.as_admin();
insert into t.ids values ('x129_e2', gen_random_uuid());
select t.as_user(t.u(2));
select public.finance_add_expense((select id from t.ids where name = 'x129_cat'), 99, current_date, 'Receipt shop', null, null, null, null, null);
select t.as_admin();
update t.ids set id = (select id from expenses where vendor = 'Receipt shop') where name = 'x129_e2';
select t.as_user(t.u(2));
select t.passes('129: owner uploads under own expense', format($$insert into storage.objects (bucket_id, name, metadata) values ('expense-receipts', %L, '{"mimetype":"application/pdf","size":1234}')$$, t.u(101)::text || '/' || (select id from t.ids where name = 'x129_e2')::text || '/' || gen_random_uuid()::text || '.pdf'));
select t.raises('129: upload under other company path refused', format($$insert into storage.objects (bucket_id, name, metadata) values ('expense-receipts', %L, '{}')$$, t.u(102)::text || '/' || (select id from t.ids where name = 'x129_e2')::text || '/' || gen_random_uuid()::text || '.pdf'), '42501');
select t.raises('129: upload for unknown expense refused', format($$insert into storage.objects (bucket_id, name, metadata) values ('expense-receipts', %L, '{}')$$, t.u(101)::text || '/' || gen_random_uuid()::text || '/' || gen_random_uuid()::text || '.pdf'), '42501');
select t.raises('129: bad extension refused', format($$insert into storage.objects (bucket_id, name, metadata) values ('expense-receipts', %L, '{}')$$, t.u(101)::text || '/' || (select id from t.ids where name = 'x129_e2')::text || '/' || gen_random_uuid()::text || '.exe'), '42501');
select t.as_user(t.u(5));
select t.raises('129: booking staff cannot upload', format($$insert into storage.objects (bucket_id, name, metadata) values ('expense-receipts', %L, '{}')$$, t.u(101)::text || '/' || (select id from t.ids where name = 'x129_e2')::text || '/' || gen_random_uuid()::text || '.pdf'), '42501');
select t.as_admin();
insert into t.ids select 'x129_path', 0::text::uuid where false;
select t.as_user(t.u(2));
select t.raises('129: register without file refused', format($$select public.finance_register_receipt(%L, %L)$$, (select id from t.ids where name = 'x129_e2'), t.u(101)::text || '/' || (select id from t.ids where name = 'x129_e2')::text || '/' || gen_random_uuid()::text || '.pdf'), 'P0002');
select t.as_admin();
create temp table f129_obj as select name from storage.objects where bucket_id = 'expense-receipts' and name like t.u(101)::text || '/%';
grant all on f129_obj to authenticated;
select t.as_user(t.u(2));
select t.passes('129: register stored file', $$select public.finance_register_receipt((select id from t.ids where name = 'x129_e2'), (select name from f129_obj limit 1))$$);
select t.eq('129: receipt copies size from storage', (select size_bytes::text from expense_receipts limit 1), '1234');
select t.as_user(t.u(7));
select t.eq('129: B cannot read A receipt rows', (select count(*)::text from expense_receipts), '0');
select t.eq('129: B cannot read A storage object', (select count(*)::text from storage.objects where bucket_id = 'expense-receipts'), '0');
select t.as_user(t.u(2));
select t.eq('129: A reads own receipt object', (select count(*)::text from storage.objects where bucket_id = 'expense-receipts'), '1');
select t.as_admin();
select t.raises('129: receipt rows append-only', $$delete from expense_receipts$$, '23514');

-- anon
select t.as_anon();
select t.raises('129: anon cannot add', $$select public.finance_add_expense(null, 1, current_date, null, null, null, null, null, null)$$, '42501');
select t.raises('129: anon cannot list', $$select * from finance_expenses(current_date - 1, current_date)$$, '42501');
select t.raises('129: helpers not callable', $$select app_private.finance_company('finance.read')$$, '42501');
