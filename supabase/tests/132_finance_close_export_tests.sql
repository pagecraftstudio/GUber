-- 132: finance close + export (0143). Owner u(2) holds finance.close; manager u(3) has read/write/export only.
select t.as_admin();
delete from t.results where name like '132: %';
insert into t.ids select 'x132_cat', id from expense_categories where company_id = t.u(101) and code = 'fuel' on conflict do nothing;
create temp table f132 as select (date_trunc('month', current_date) - interval '1 day')::date as lm_end, (date_trunc('month', current_date - interval '1 month'))::date as lm_start, date_trunc('month', current_date)::date as tm_start;
grant all on f132 to authenticated;

-- an expense in last month, made before the close
select t.as_user(t.u(2));
select public.finance_add_expense((select id from t.ids where name = 'x132_cat'), 77, (select lm_start + 14 from f132), 'old-month', null, null, null, null, null);
select t.as_admin();
insert into t.ids select 'x132_old', id from expenses where vendor = 'old-month';

-- who can close
select t.as_user(t.u(3));
select t.raises('132: manager cannot close', $$select public.finance_close_month((select lm_start from f132))$$, '42501');
select t.as_user(t.u(2));
select t.raises('132: current month cannot be closed', $$select public.finance_close_month(current_date)$$, '22023');
select t.passes('132: owner closes last month', $$select public.finance_close_month((select lm_start from f132))$$);
select t.raises('132: closing again refused', $$select public.finance_close_month((select lm_start from f132))$$, '23514');
select t.eq('132: state shows the close', (select closed_through::text from finance_close_state() where is_current), (select lm_end::text from f132));

-- what a closed period freezes
select t.raises('132: new expense in a closed month refused', $$select public.finance_add_expense((select id from t.ids where name = 'x132_cat'), 5, (select lm_end from f132), null, null, null, null, null, null)$$, '23514');
select t.passes('132: expense in the open month allowed', $$select public.finance_add_expense((select id from t.ids where name = 'x132_cat'), 5, (select tm_start from f132), 'open-month', null, null, null, null, null)$$);
select t.raises('132: payroll run for a closed month refused', $$select public.finance_payroll_create((select lm_start from f132))$$, '23514');
select public.finance_void_expense((select id from t.ids where name = 'x132_old'), 'wrong amount');
select t.as_admin();
select t.eq('132: void of a closed-month expense is dated in the first open day', (select spent_on::text from expenses where reverses_id = (select id from t.ids where name = 'x132_old')), (select (lm_end + 1)::text from f132));
select t.as_user(t.u(2));
select t.eq('132: closed month range still shows it as an expense (not voided)', (select voided::text from finance_expenses((select lm_start from f132), (select lm_end from f132)) where vendor = 'old-month'), 'false');
select t.eq('132: range that includes the reversal shows it voided', (select voided::text from finance_expenses((select lm_start from f132), current_date) where vendor = 'old-month'), 'true');
select t.eq('132: export ledger nets the void to zero over both months', (select sum(amount)::text from finance_export_expenses((select lm_start from f132), current_date) where vendor = 'old-month' or reason = 'wrong amount'), '0.00');
select t.eq('132: closed month export keeps the original row only', (select count(*)::text from finance_export_expenses((select lm_start from f132), (select lm_end from f132)) where vendor = 'old-month'), '1');

-- reopen
select t.as_user(t.u(3));
select t.raises('132: manager cannot reopen', $$select public.finance_reopen('please')$$, '42501');
select t.as_user(t.u(2));
select t.raises('132: reopen needs a reason', $$select public.finance_reopen('x')$$, '22023');
select t.passes('132: owner reopens', $$select public.finance_reopen('forgot an invoice')$$);
select t.eq('132: nothing closed afterwards', (select coalesce(closed_through::text, 'none') from finance_close_state() where is_current), 'none');
select t.raises('132: nothing left to reopen', $$select public.finance_reopen('again please')$$, '23514');
select t.passes('132: closed-month expense allowed after reopen', $$select public.finance_add_expense((select id from t.ids where name = 'x132_cat'), 6, (select lm_end from f132), 'reopened', null, null, null, null, null)$$);
select t.eq('132: log keeps both rows', (select count(*)::text from finance_close_state()), '2');
select t.as_admin();
select t.raises('132: close log is append-only (update)', $$update finance_closes set reason = 'x'$$, '23514');
select t.raises('132: close log is append-only (delete)', $$delete from finance_closes$$, '23514');

-- export access and isolation
select t.as_user(t.u(3));
select t.passes('132: manager can export', $$select * from finance_export_expenses(current_date - 5, current_date)$$);
select t.passes('132: manager can export revenue', $$select * from finance_export_revenue(current_date - 5, current_date)$$);
select t.passes('132: manager can export payroll', $$select * from finance_export_payroll(current_date - 5, current_date)$$);
select t.as_user(t.u(5));
select t.raises('132: booking staff cannot export', $$select * from finance_export_expenses(current_date - 5, current_date)$$, '42501');
select t.as_user(t.u(7));
select t.eq('132: B sees none of A expense export', (select count(*)::text from finance_export_expenses(current_date - 60, current_date) where vendor in ('old-month', 'open-month')), '0');
select t.eq('132: B sees none of A payroll export', (select count(*)::text from finance_export_payroll(current_date - 60, current_date)), '0');
select t.eq('132: B reads no A close rows', (select count(*)::text from finance_closes), '0');
select t.as_user(t.u(2));
select t.eq('132: A reads its close log directly', (select (count(*) > 0)::text from finance_closes), 'true');
select t.raises('132: export range over a year refused', $$select * from finance_export_revenue(current_date - 400, current_date)$$, '22023');
select t.as_anon();
select t.raises('132: anon cannot close', $$select public.finance_close_month(current_date - 40)$$, '42501');
select t.raises('132: anon cannot export', $$select * from finance_export_revenue(current_date - 1, current_date)$$, '42501');
