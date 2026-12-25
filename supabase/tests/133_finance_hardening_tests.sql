-- 133: finance hardening. Catalog-driven, so a future finance table or function that forgets RLS, the tenant guard or a grant fails here.
select t.as_admin();
delete from t.results where name like '133: %';
create temp table f133_tables (name text);
insert into f133_tables values ('expense_categories'), ('expenses'), ('expense_receipts'), ('driver_pay_profiles'), ('payroll_runs'), ('payroll_lines'), ('payroll_payments'), ('finance_closes'), ('booking_payments');
grant select on f133_tables to authenticated;

select t.eq('133: every finance table has RLS on', (select coalesce(string_agg(f.name, ','), 'none') from f133_tables f join pg_class c on c.relname = f.name and c.relnamespace = 'public'::regnamespace where not c.relrowsecurity), 'none');
select t.eq('133: every finance table has the tenant guard', (select coalesce(string_agg(f.name, ','), 'none') from f133_tables f where not exists (select 1 from pg_trigger g where g.tgrelid = ('public.' || f.name)::regclass and g.tgname = '000_tenant_guard')), 'none');
select t.eq('133: anon has no privilege on any finance table', (select coalesce(string_agg(f.name, ','), 'none') from f133_tables f where has_table_privilege('anon', 'public.' || f.name, 'select,insert,update,delete')), 'none');
select t.eq('133: clients can only select (no insert/update/delete) on finance tables', (select coalesce(string_agg(f.name, ','), 'none') from f133_tables f where has_table_privilege('authenticated', 'public.' || f.name, 'insert,update,delete')), 'none');
select t.eq('133: every finance table has a select policy', (select coalesce(string_agg(f.name, ','), 'none') from f133_tables f where not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = f.name and p.cmd = 'SELECT')), 'none');

-- the ledgers that must never change
select t.eq('133: append-only triggers on ledgers', (select coalesce(string_agg(n, ','), 'none') from unnest(array['expenses', 'expense_receipts', 'driver_pay_profiles', 'payroll_payments', 'finance_closes']) n
  where not exists (select 1 from pg_trigger g where g.tgrelid = ('public.' || n)::regclass and not g.tgisinternal and g.tgtype & 16 = 16 and g.tgtype & 8 = 8)), 'none');

-- every public finance_* function: definer, locked search_path, anon cannot run it, signed-in users can
select t.eq('133: finance functions are security definer with an empty search_path', (select coalesce(string_agg(p.proname, ','), 'none') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'finance\_%'
  and (not p.prosecdef or not coalesce(p.proconfig, '{}') @> array['search_path=""'])), 'none');
select t.eq('133: anon cannot execute any finance function', (select coalesce(string_agg(p.proname, ','), 'none') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'finance\_%' and has_function_privilege('anon', p.oid, 'execute')), 'none');
select t.eq('133: signed-in users can execute every finance function', (select coalesce(string_agg(p.proname, ','), 'none') from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'finance\_%' and not has_function_privilege('authenticated', p.oid, 'execute')), 'none');
select t.eq('133: finance internals are not callable by clients', (select coalesce(string_agg(p.proname, ','), 'none') from pg_proc p where p.pronamespace = 'app_private'::regnamespace
  and p.proname in ('finance_company', 'finance_revenue_lines', 'finance_closed_through', 'payroll_fill', 'expenses_period_guard', 'payroll_run_guard', 'payroll_line_guard', 'seed_expense_categories') and has_function_privilege('authenticated', p.oid, 'execute')), 'none');
select t.eq('133: receipts bucket is private with a size cap', (select (not public and file_size_limit = 5242880)::text from storage.buckets where id = 'expense-receipts'), 'true');

-- company B (owner u(7)) reads none of company A's rows, table by table
do $$ declare r record; n bigint; bad text := ''; begin
  perform t.as_user(t.u(7));
  for r in select name from f133_tables loop
    execute format('select count(*) from public.%I where company_id = %L', r.name, t.u(101)) into n;
    if n > 0 then bad := bad || r.name || ','; end if;
  end loop;
  perform t.as_admin();
  insert into t.results (ok, name, detail) values (coalesce(nullif(bad, ''), 'none') = 'none', '133: company B reads no company A finance rows', nullif(bad, ''));
end $$;
-- and the A tables actually hold rows (so the check above means something)
select t.eq('133: fixtures exist for A (expenses, payroll, categories)', (select ((select count(*) from expenses where company_id = t.u(101)) > 0 and (select count(*) from payroll_runs where company_id = t.u(101)) > 0 and (select count(*) from expense_categories where company_id = t.u(101)) > 0)::text), 'true');

-- A's driver (a company user without finance permissions) sees nothing and cannot call anything
select t.as_user(t.u(6));
select t.eq('133: driver reads no finance rows', (select ((select count(*) from expenses) + (select count(*) from payroll_lines) + (select count(*) from driver_pay_profiles) + (select count(*) from finance_closes))::text), '0');
select t.raises('133: driver cannot read payroll', $$select * from finance_payroll(current_date)$$, '42501');
select t.raises('133: driver cannot export', $$select * from finance_export_expenses(current_date - 1, current_date)$$, '42501');

-- platform support can read but not write
select t.as_user(t.u(9));
select t.passes('133: platform support can read finance tables', $$select count(*) from expenses$$);
select t.raises('133: platform support cannot add an expense', $$select public.finance_add_expense(null, 1, current_date, null, null, null, null, null, null)$$, '42501');
select t.as_admin();
