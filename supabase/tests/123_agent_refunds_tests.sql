-- 123: agent refund requests (0134). Requires 01 fixtures + 0128..0134.
select t.as_admin();
delete from t.results where name like 's123: %';
insert into auth.users (id, email) values (t.u(123001), 's123owner@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(123001), t.u(101), 'S123 route', 'X', 'Y');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(123011), t.u(101), t.u(123001), t.u(225), t.u(234), now() + interval '360 day', now() + interval '360 day 1 hour', 100, 10, 'scheduled'),
  (t.u(123012), t.u(101), t.u(123001), t.u(225), t.u(234), now() + interval '361 day', now() + interval '361 day 1 hour', 100, 10, 'scheduled'),
  (t.u(123013), t.u(101), t.u(123001), t.u(225), t.u(234), now() + interval '362 day', now() + interval '362 day 1 hour', 100, 10, 'scheduled');
select t.as_user(t.u(1));
create temp table s123 as select public.admin_create_agent('S123 Agent', 's123owner@test.dev') a;
grant all on s123 to authenticated;
select public.admin_set_agent_status(a, 'active') from s123;
select t.as_user(t.u(123001));
create temp table s123b as select public.agent_save_branch((select a from s123), null, 'Tama', null, null, null, null, 'active') b;
grant all on s123b to authenticated;
select t.as_user(t.u(1));
create temp table s123g as select public.admin_propose_agreement((select a from s123), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'weekly') g;
grant all on s123g to authenticated;
select t.as_user(t.u(2));
select public.company_respond_agreement((select g from s123g), true);
select public.company_set_agreement_routes((select g from s123g), array[t.u(123001)]);
select t.as_user(t.u(1));
select public.admin_wallet_topup((select a from s123), t.u(101), 500, 'BANK-S123', 'topup-s123-0001');

select t.as_user(t.u(123001));
create temp table s123c as select public.agent_create_booking_request((select a from s123), (select b from s123b), t.u(123011), 'Sara', '+201003456791', 2, 'cash', 'key-s123-0001') j;
create temp table s123p as select public.agent_create_booking_request((select a from s123), (select b from s123b), t.u(123012), 'Ali', '+201003456792', 1, 'prepaid', 'key-s123-0002') j;
create temp table s123u as select public.agent_create_booking_request((select a from s123), (select b from s123b), t.u(123013), 'Unpaid', '+201003456793', 1, 'cash', 'key-s123-0003') j;
grant all on s123c, s123p, s123u to authenticated;
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s123c))::uuid, true);
select public.company_decide_agent_booking(((select j->>'request_id' from s123p))::uuid, true);
select public.company_decide_agent_booking(((select j->>'request_id' from s123u))::uuid, true);
select t.as_user(t.u(123001));
select public.agent_record_cash_collection(((select j->>'request_id' from s123c))::uuid, 'RCPT-S123');

select t.raises('s123: unpaid sale cannot be refunded', $$select public.agent_create_refund_request(((select j->>'request_id' from s123u))::uuid, 'x')$$, '23514');
create temp table s123rc as select public.agent_create_refund_request(((select j->>'request_id' from s123c))::uuid, 'customer changed mind') j;
create temp table s123rp as select public.agent_create_refund_request(((select j->>'request_id' from s123p))::uuid, 'customer changed mind') j;
grant all on s123rc, s123rp to authenticated;
select t.eq('s123: policy allows full refund far from departure', (select (j->>'policy_allowed_amount')::numeric from s123rc), 200::numeric);
select t.raises('s123: second open request refused', $$select public.agent_create_refund_request(((select j->>'request_id' from s123c))::uuid, 'again')$$, '23505');
select t.eq('s123: agent sees its refund requests', (select count(*) from public.agent_my_refund_requests((select a from s123))), 2::bigint);

select t.as_user(t.u(7));
select t.raises('s123: company B cannot decide', $$select public.company_decide_agent_refund(((select j->>'refund_id' from s123rc))::uuid, true)$$, 'P0002');
select t.eq('s123: company B sees no refund requests', (select count(*) from public.company_agent_refund_requests()), 0::bigint);
select t.as_user(t.u(5));
select t.raises('s123: booking staff cannot decide', $$select public.company_decide_agent_refund(((select j->>'refund_id' from s123rc))::uuid, true)$$, 'P0002');
select t.as_user(t.u(123001));
select t.raises('s123: agent cannot decide', $$select public.company_decide_agent_refund(((select j->>'refund_id' from s123rc))::uuid, true)$$, 'P0002');

select t.as_user(t.u(2));
select t.eq('s123: company sees both', (select count(*) from public.company_agent_refund_requests()), 2::bigint);
select t.raises('s123: reject needs a reason', $$select public.company_decide_agent_refund(((select j->>'refund_id' from s123rc))::uuid, false)$$, '22023');
select t.eq('s123: approve cash refund', (select public.company_decide_agent_refund(((select j->>'refund_id' from s123rc))::uuid, true, 'ok')->>'status'), 'completed');
select t.eq('s123: approve prepaid refund', (select public.company_decide_agent_refund(((select j->>'refund_id' from s123rp))::uuid, true)->>'status'), 'completed');
select t.raises('s123: cannot decide twice', $$select public.company_decide_agent_refund(((select j->>'refund_id' from s123rc))::uuid, true)$$, '23514');
select t.as_admin();
select t.eq('s123: cash booking cancelled', (select b.status from bookings b join agent_booking_requests r on r.booking_id = b.id where r.id = ((select j->>'request_id' from s123c))::uuid), 'cancelled');
select t.eq('s123: cash payment refunded', (select status from agent_payment_records where request_id = ((select j->>'request_id' from s123c))::uuid), 'refunded');
select t.eq('s123: commission voided (cash)', (select status from agent_commission_entries where request_id = ((select j->>'request_id' from s123c))::uuid), 'voided');
select t.eq('s123: prepaid payment refunded', (select status from agent_payment_records where request_id = ((select j->>'request_id' from s123p))::uuid), 'refunded');
select t.eq('s123: wallet back to 500', (select available_balance from agent_wallet_accounts where agent_id = (select a from s123) and company_id = t.u(101)), 500::numeric);
select t.eq('s123: seats released', (select seats_booked::bigint from trips where id = t.u(123011)), 0::bigint);
select t.eq('s123: refund rows completed', (select count(*) from agent_refund_requests where agent_id = (select a from s123) and status = 'completed'), 2::bigint);

-- policy window: trip inside the window -> allowed amount 0; company can still reject
update company_settings set cancellation_window_hours = 20000 where company_id = t.u(101);
select t.as_user(t.u(123001));
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s123u))::uuid, true) where false;
select t.as_user(t.u(123001));
select public.agent_record_cash_collection(((select j->>'request_id' from s123u))::uuid, 'RCPT-S123U');
create temp table s123ru as select public.agent_create_refund_request(((select j->>'request_id' from s123u))::uuid, 'late') j;
grant all on s123ru to authenticated;
select t.as_admin();
update company_settings set cancellation_window_hours = 24 where company_id = t.u(101);
select t.as_user(t.u(123001));
select t.eq('s123: inside the window the policy allows 0', (select (j->>'policy_allowed_amount')::numeric from s123ru), 0::numeric);
select t.as_user(t.u(2));
select t.eq('s123: company rejects with reason', (select public.company_decide_agent_refund(((select j->>'refund_id' from s123ru))::uuid, false, 'inside the window')->>'status'), 'rejected');
select t.as_admin();
select t.eq('s123: rejected leaves the booking confirmed', (select b.status from bookings b join agent_booking_requests r on r.booking_id = b.id where r.id = ((select j->>'request_id' from s123u))::uuid), 'confirmed');
-- departed trip: no request
update trips set departure_at = now() - interval '40 day', arrival_at = now() - interval '40 day' + interval '1 hour' where id = t.u(123013);
select t.as_user(t.u(123001));
select t.raises('s123: departed trip cannot be refunded', $$select public.agent_create_refund_request(((select j->>'request_id' from s123u))::uuid, 'x')$$, '23514');
