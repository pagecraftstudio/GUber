-- 131: finance payroll (0142). Company A drivers: u(231) (user u(6)), u(232), u(234). Owner u(2) can close, manager u(3) can write only.
select t.as_admin();
delete from t.results where name like '131: %';
-- completed trips in the current month (Cairo): 3 for driver 231, 1 for 232; plus one scheduled and one cancelled for 231 that must not count
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status)
select t.u(131000 + n), t.u(101), t.u(201), t.u(225), d, (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 hour' * (n * 3)) at time zone 'Africa/Cairo',
       (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 hour' * (n * 3 + 1)) at time zone 'Africa/Cairo', 40, 10, st
from (values (1, t.u(231), 'completed'), (2, t.u(231), 'completed'), (3, t.u(231), 'completed'), (4, t.u(232), 'completed'), (5, t.u(231), 'scheduled'), (6, t.u(231), 'cancelled')) v(n, d, st);

-- pay rules
select t.as_user(t.u(2));
select public.finance_set_driver_pay(t.u(231), 3000, 50, current_date - 400);
select public.finance_set_driver_pay(t.u(232), 0, 100, current_date - 400);
select t.as_user(t.u(3));
select t.passes('131: manager can set a pay rule', $$select public.finance_set_driver_pay(t.u(234), 10, 1, current_date + 400)$$);
select t.as_user(t.u(4));
select t.raises('131: operations cannot set pay', $$select public.finance_set_driver_pay(t.u(231), 1, 1, current_date)$$, '42501');
select t.raises('131: operations cannot read pay', $$select * from finance_driver_pay()$$, '42501');
select t.as_user(t.u(7));
select t.raises('131: B cannot set pay for an A driver', $$select public.finance_set_driver_pay(t.u(231), 1, 1, current_date)$$, 'P0002');
select t.as_user(t.u(2));
select t.raises('131: duplicate start date refused', $$select public.finance_set_driver_pay(t.u(231), 1, 1, current_date - 400)$$, '23505');
select t.raises('131: negative salary refused', $$select public.finance_set_driver_pay(t.u(231), -1, 1, current_date)$$, '22023');
select t.eq('131: current rule is shown', (select monthly_salary::text || '/' || per_trip_rate::text from finance_driver_pay() where driver_id = t.u(231)), '3000.00/50.00');
select t.eq('131: a future rule is not current yet', (select coalesce(monthly_salary::text, 'none') from finance_driver_pay() where driver_id = t.u(234)), 'none');

-- create the run
select t.as_user(t.u(5));
select t.raises('131: booking staff cannot create a run', $$select public.finance_payroll_create(current_date)$$, '42501');
select t.as_user(t.u(2));
select t.raises('131: future month refused', $$select public.finance_payroll_create(current_date + 60)$$, '22023');
select public.finance_payroll_create(current_date);
select t.raises('131: one run per month', $$select public.finance_payroll_create(current_date)$$, '23505');
select t.eq('131: lines only for drivers with a rule', (select count(*)::text from finance_payroll(current_date)), '2');
select t.eq('131: driver 231 pay = salary + 3 completed trips x rate', (select net::text || '/' || trips_count::text from finance_payroll(current_date) where driver_id = t.u(231)), (3000 + 50 * (select count(*) from trips where driver_id = t.u(231) and status = 'completed' and (departure_at at time zone 'Africa/Cairo')::date >= date_trunc('month', now() at time zone 'Africa/Cairo')::date and (departure_at at time zone 'Africa/Cairo')::date < (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 month')::date))::text || '.00/' || (select count(*) from trips where driver_id = t.u(231) and status = 'completed' and (departure_at at time zone 'Africa/Cairo')::date >= date_trunc('month', now() at time zone 'Africa/Cairo')::date and (departure_at at time zone 'Africa/Cairo')::date < (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 month')::date)::text);
select t.eq('131: driver 232 per-trip only', (select net::text from finance_payroll(current_date) where driver_id = t.u(232)), '100.00');
select t.as_admin();
insert into t.ids select 'x131_run', id from payroll_runs where company_id = t.u(101) and period_month = date_trunc('month', current_date)::date;
insert into t.ids select 'x131_l231', id from payroll_lines where run_id = (select id from t.ids where name = 'x131_run') and driver_id = t.u(231);

-- edit lines
select t.as_user(t.u(3));
select t.passes('131: manager edits a line', $$select public.finance_payroll_set_line((select id from t.ids where name = 'x131_l231'), 100, 200, 50, 'advance paid on the 5th')$$);
select t.eq('131: net after bonus, advance, deduction', (select net::text from finance_payroll(current_date) where driver_id = t.u(231)), (3000 + 50 * (select count(*) from trips where driver_id = t.u(231) and status = 'completed' and (departure_at at time zone 'Africa/Cairo')::date >= date_trunc('month', now() at time zone 'Africa/Cairo')::date and (departure_at at time zone 'Africa/Cairo')::date < (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 month')::date) - 150)::text || '.00');
select t.raises('131: net cannot go negative', $$select public.finance_payroll_set_line((select id from t.ids where name = 'x131_l231'), 0, 99999, 0, null)$$, '23514');
select t.raises('131: negative bonus refused', $$select public.finance_payroll_set_line((select id from t.ids where name = 'x131_l231'), -1, 0, 0, null)$$, '22023');
select t.passes('131: refresh keeps the manual fields', $$select public.finance_payroll_refresh((select id from t.ids where name = 'x131_run'))$$);
select t.eq('131: bonus survives refresh', (select bonus::text from finance_payroll(current_date) where driver_id = t.u(231)), '100.00');
select t.as_user(t.u(7));
select t.raises('131: B cannot edit an A line', $$select public.finance_payroll_set_line((select id from t.ids where name = 'x131_l231'), 1, 0, 0, null)$$, 'P0002');
select t.eq('131: B sees no A payroll', (select count(*)::text from finance_payroll(current_date)), '0');
select t.eq('131: B reads no A lines directly', (select count(*)::text from payroll_lines), '0');

-- approve and pay
select t.as_user(t.u(3));
select t.raises('131: manager cannot approve (no finance.close)', $$select public.finance_payroll_approve((select id from t.ids where name = 'x131_run'))$$, '42501');
select t.as_user(t.u(2));
select t.raises('131: cannot pay a draft', $$select public.finance_payroll_pay((select id from t.ids where name = 'x131_run'), current_date)$$, '23514');
select t.passes('131: owner approves', $$select public.finance_payroll_approve((select id from t.ids where name = 'x131_run'))$$);
select t.raises('131: cannot approve twice', $$select public.finance_payroll_approve((select id from t.ids where name = 'x131_run'))$$, '23514');
select t.raises('131: approved run cannot be edited', $$select public.finance_payroll_set_line((select id from t.ids where name = 'x131_l231'), 0, 0, 0, null)$$, '23514');
select t.raises('131: approved run cannot be refreshed', $$select public.finance_payroll_refresh((select id from t.ids where name = 'x131_run'))$$, '23514');
select t.as_user(t.u(3));
select t.raises('131: manager cannot pay', $$select public.finance_payroll_pay((select id from t.ids where name = 'x131_run'), current_date)$$, '42501');
select t.as_user(t.u(2));
select t.raises('131: future pay date refused', $$select public.finance_payroll_pay((select id from t.ids where name = 'x131_run'), current_date + 9)$$, '22023');
select t.eq('131: paying writes one expense per driver', (select (public.finance_payroll_pay((select id from t.ids where name = 'x131_run'), current_date)->>'expenses')), '2');
select t.raises('131: cannot pay twice', $$select public.finance_payroll_pay((select id from t.ids where name = 'x131_run'), current_date)$$, '23514');
select t.eq('131: expenses are in driver pay, linked to the driver, equal to net', (select string_agg(e.amount::text, ',' order by e.amount) from expenses e join payroll_payments pp on pp.expense_id = e.id join expense_categories c on c.id = e.category_id where c.code = 'driver_pay' and e.driver_id in (t.u(231), t.u(232))), (select string_agg(x, ',' order by x::numeric) from unnest(array['100.00', (3000 + 50 * (select count(*) from trips where driver_id = t.u(231) and status = 'completed' and (departure_at at time zone 'Africa/Cairo')::date >= date_trunc('month', now() at time zone 'Africa/Cairo')::date and (departure_at at time zone 'Africa/Cairo')::date < (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 month')::date) - 150)::text || '.00']) x));
select t.eq('131: run is paid', (select status from finance_payroll(current_date) limit 1), 'paid');
select t.as_admin();
select t.raises('131: paid line frozen', $$update payroll_lines set bonus = 0$$, '23514');
select t.raises('131: run cannot go back', $$update payroll_runs set status = 'draft'$$, '23514');
select t.raises('131: run cannot be deleted', $$delete from payroll_runs$$, '23514');
select t.raises('131: payments append-only', $$delete from payroll_payments$$, '23514');
select t.raises('131: pay rules append-only', $$update driver_pay_profiles set monthly_salary = 1$$, '23514');

-- anon
select t.as_anon();
select t.raises('131: anon cannot read payroll', $$select * from finance_payroll(current_date)$$, '42501');
select t.raises('131: anon cannot pay', $$select public.finance_payroll_pay(null, current_date)$$, '42501');
