-- 127: booking payment ledger (0138). Requires 01 fixtures (run after 05).
select t.as_admin();
create table if not exists t.ids (name text primary key, id uuid);
alter table t.ids disable row level security;
grant all on t.ids to anon, authenticated;
create or replace function t.err_of(stmt text) returns text language plpgsql as
  $$ begin execute stmt; return 'NO ERROR'; exception when others then return sqlstate || '|' || sqlerrm; end $$;
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(127001), t.u(101), t.u(201), t.u(225), t.u(234), now() + interval '420 day', now() + interval '420 day 2 hours', 30, 10, 'scheduled')
  on conflict do nothing;
delete from t.ids where name like 'l127_%';

select t.as_user(t.u(5));   -- booking staff A
select public.create_booking(t.u(127001), 'Ledger Lou', '+201000127001', 2, p_idempotency_key => 'led-1');
select t.as_admin();
insert into t.ids select 'l127_b', id from bookings where customer_id = (select id from customers where phone = '+201000127001' and company_id = t.u(101));
select t.eq('127: a new unpaid booking has no ledger rows', (select count(*)::text from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), '0');

select t.as_user(t.u(5));
select public.set_booking_amount_paid((select id from t.ids where name = 'l127_b'), 25);
select t.as_admin();
select t.eq('127: first amount writes one payment row', (select count(*) || '/' || min(kind) || '/' || min(amount) from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), '1/payment/25.00');
select t.eq('127: the row records who and what', (select (recorded_by = t.u(5))::text || '/' || method || '/' || status || '/' || currency from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), 'true/other/succeeded/' || (select currency from bookings where id = (select id from t.ids where name = 'l127_b')));

select t.as_user(t.u(5));
select public.set_booking_amount_paid((select id from t.ids where name = 'l127_b'), 60);
select public.set_booking_amount_paid((select id from t.ids where name = 'l127_b'), 10.5);
select t.as_admin();
select t.eq('127: raising pays the difference, lowering refunds the difference', (select string_agg(kind || ':' || amount, ',' order by paid_at, amount) from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), 'payment:25.00,payment:35.00,refund:49.50');
select t.eq('127: ledger sum equals amount_paid', (select (sum(case when kind = 'refund' then -amount else amount end))::text from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), (select amount_paid::text from bookings where id = (select id from t.ids where name = 'l127_b')));

-- legacy status RPC goes through the same trigger
select t.as_user(t.u(5));
select public.set_booking_payment_status((select id from t.ids where name = 'l127_b'), 'paid');
select public.set_booking_payment_status((select id from t.ids where name = 'l127_b'), 'refunded');
select t.as_admin();
select t.eq('127: legacy paid then refunded add a payment and a refund', (select count(*) filter (where kind = 'payment')::text || '/' || count(*) filter (where kind = 'refund')::text from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), '3/2');
select t.eq('127: and the sum is back to zero', (select coalesce(sum(case when kind = 'refund' then -amount else amount end), 0)::text from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), '0.00');

-- method from the transaction setting; garbage falls back to other
select set_config('app.payment_method', 'cash', false);
update bookings set amount_paid = 5 where id = (select id from t.ids where name = 'l127_b');
select set_config('app.payment_method', 'bitcoin', false);
update bookings set amount_paid = 8 where id = (select id from t.ids where name = 'l127_b');
select set_config('app.payment_method', '', false);
select t.eq('127: method setting is used when valid, otherwise other', (select string_agg(method, ',' order by paid_at, amount) from (select * from booking_payments where booking_id = (select id from t.ids where name = 'l127_b') order by paid_at desc, amount limit 2) x), 'cash,other');

-- append-only, even for the owner role
select t.eq('127: update refused', t.err_of(format('update booking_payments set amount = 1 where booking_id = %L', (select id from t.ids where name = 'l127_b'))), '23514|the payment ledger is append-only: add a correcting entry instead');
select t.eq('127: delete refused', left(t.err_of(format('delete from booking_payments where booking_id = %L', (select id from t.ids where name = 'l127_b'))), 5), '23514');

-- clients cannot write the ledger
select t.as_user(t.u(5));
select t.eq('127: staff cannot insert ledger rows', left(t.err_of(format('insert into booking_payments (company_id, booking_id, amount, currency, method, status) values (%L, %L, 1, ''EGP'', ''cash'', ''succeeded'')', t.u(101), (select id from t.ids where name = 'l127_b'))), 5), '42501');

-- tenant isolation: company B sees none of A's ledger, company A staff sees theirs
select t.eq('127: company A staff can read their ledger', (select (count(*) > 0)::text from booking_payments where booking_id = (select id from t.ids where name = 'l127_b')), 'true');
select t.as_user(t.u(7));   -- owner of company B
select t.eq('127: company B reads none of company A ledger', (select count(*)::text from booking_payments where company_id = t.u(101)), '0');

-- global invariant over every booking in the database
select t.as_admin();
select t.eq('127: no booking disagrees with its ledger', (select count(*)::text from bookings b where b.amount_paid <> coalesce((select sum(case when p.kind = 'refund' then -p.amount else p.amount end) from booking_payments p where p.booking_id = b.id), 0)), '0');
