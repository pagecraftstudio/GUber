-- 130: finance profit (0141). Needs 128 (trip t.u(128001) with paid bookings in A) and 129 helpers.
select t.as_admin();
delete from t.results where name like '130: %';
insert into t.ids select 'x130_cat', id from expense_categories where company_id = t.u(101) and code = 'other' on conflict do nothing;
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(130001), t.u(101), t.u(201), t.u(225), t.u(234), now() + interval '440 day', now() + interval '440 day 2 hours', 40, 10, 'scheduled') on conflict do nothing;

-- four expenses on a quiet past day: trip-linked 30 (trip 130001), bus-only 20, route-only 10, unlinked 5
select t.as_user(t.u(2));
select public.finance_add_expense((select id from t.ids where name = 'x130_cat'), 30, current_date - 3, 'p-trip', null, null, t.u(130001), null, null);
select public.finance_add_expense((select id from t.ids where name = 'x130_cat'), 20, current_date - 3, 'p-bus', null, t.u(225), null, null, null);
select public.finance_add_expense((select id from t.ids where name = 'x130_cat'), 10, current_date - 3, 'p-route', null, null, null, t.u(201), null);
select public.finance_add_expense((select id from t.ids where name = 'x130_cat'), 5, current_date - 3, 'p-none', null, null, null, null, null);

select t.eq('130: trip view: trip expense lands on the trip', (select expenses::text from finance_profit(current_date - 3, current_date - 3, 'trip') where entity_id = t.u(130001)), '30.00');
select t.eq('130: trip view: everything else is one unattributed row', (select expenses::text from finance_profit(current_date - 3, current_date - 3, 'trip') where entity_id is null), '35.00');
select t.eq('130: bus view: bus-only plus trip bus', (select expenses::text from finance_profit(current_date - 3, current_date - 3, 'bus') where entity_id = t.u(225)), '50.00');
select t.eq('130: bus view unattributed (route-only and unlinked)', (select expenses::text from finance_profit(current_date - 3, current_date - 3, 'bus') where entity_id is null), '15.00');
select t.eq('130: route view: trip route plus route-only', (select expenses::text from finance_profit(current_date - 3, current_date - 3, 'route') where entity_id = t.u(201)), '40.00');
select t.eq('130: route view unattributed (bus-only and unlinked)', (select expenses::text from finance_profit(current_date - 3, current_date - 3, 'route') where entity_id is null), '25.00');
select t.eq('130: labels', (select label from finance_profit(current_date - 3, current_date - 3, 'bus') where entity_id = t.u(225)), (select plate_number from buses where id = t.u(225)));
select t.eq('130: profit is negative with no revenue', (select profit::text from finance_profit(current_date - 3, current_date - 3, 'trip') where entity_id = t.u(130001)), '-30.00');

-- reconciliation over today (all sources + all expenses): sum(profit) = revenue - expenses in every view
select t.as_admin();
create temp table f130 as select 1 as n;
grant all on f130 to authenticated;
select t.as_user(t.u(2));
select t.eq('130: every view reconciles to revenue minus expenses', (
  select string_agg(distinct ((select sum(profit) from finance_profit(current_date - 5, current_date + 1, v))
     = (select coalesce(sum(amount), 0) from finance_revenue(current_date - 5, current_date + 1)) - (select coalesce(sum(case when kind = 'reversal' then -amount else amount end), 0) from expenses where company_id = t.u(101) and spent_on between current_date - 5 and current_date + 1))::text, ',')
  from unnest(array['trip', 'bus', 'route']) v), 'true');
select t.eq('130: trip 128001 revenue equals its net booking payments', (select revenue::text from finance_profit(current_date - 5, current_date + 1, 'trip') where entity_id = t.u(128001)),
  (select sum(case when p.kind = 'refund' then -p.amount else p.amount end)::text from booking_payments p join bookings b on b.id = p.booking_id where b.trip_id = t.u(128001) and p.status = 'succeeded'));

-- a voided expense nets to zero
select public.finance_add_expense((select id from t.ids where name = 'x130_cat'), 7, current_date - 4, 'p-void', null, null, t.u(130001), null, null);
select t.as_admin();
insert into t.ids select 'x130_void', id from expenses where vendor = 'p-void';
select t.as_user(t.u(2));
select public.finance_void_expense((select id from t.ids where name = 'x130_void'), 'wrong trip');
select t.eq('130: voided expense nets to zero', (select coalesce(sum(expenses), 0)::text from finance_profit(current_date - 4, current_date - 4, 'trip')), '0.00');

-- access
select t.as_user(t.u(7));
select t.eq('130: B owner sees none of A trip', (select count(*)::text from finance_profit(current_date - 5, current_date + 1, 'trip') where entity_id = t.u(130001)), '0');
select t.as_user(t.u(4));
select t.raises('130: operations refused', $$select * from finance_profit(current_date - 1, current_date, 'trip')$$, '42501');
select t.as_user(t.u(2));
select t.raises('130: bad grouping refused', $$select * from finance_profit(current_date - 1, current_date, 'driver')$$, '22023');
select t.raises('130: reversed range refused', $$select * from finance_profit(current_date, current_date - 1, 'trip')$$, '22023');
select t.raises('130: range over a year refused', $$select * from finance_profit(current_date - 400, current_date, 'trip')$$, '22023');
select t.as_anon();
select t.raises('130: anon refused', $$select * from finance_profit(current_date - 1, current_date, 'trip')$$, '42501');
