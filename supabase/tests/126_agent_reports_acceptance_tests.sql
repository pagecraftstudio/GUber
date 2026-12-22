-- 126: agent reports (0137) plus acceptance gaps of plan section 18. Requires 01 fixtures + 0128..0137.
select t.as_admin();
delete from t.results where name like 's126: %';
insert into auth.users (id, email) values (t.u(126001), 's126a@test.dev'), (t.u(126002), 's126b@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(126001), t.u(101), 'S126 route', 'X', 'Y'), (t.u(126002), t.u(101), 'S126 other', 'X', 'Z');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(126011), t.u(101), t.u(126001), t.u(225), t.u(234), now() + interval '380 day', now() + interval '380 day 1 hour', 100, 3, 'scheduled'),
  (t.u(126012), t.u(101), t.u(126002), t.u(225), t.u(234), now() + interval '381 day', now() + interval '381 day 1 hour', 100, 3, 'scheduled');
select t.as_user(t.u(1));
create temp table s126 as select public.admin_create_agent('S126 A', 's126a@test.dev') a, public.admin_create_agent('S126 B', 's126b@test.dev') b;
grant all on s126 to authenticated;
select public.admin_set_agent_status(a, 'active') from s126;
select public.admin_set_agent_status(b, 'active') from s126;
select t.as_user(t.u(126001));
create temp table s126a_br as select public.agent_save_branch((select a from s126), null, 'Tama', null, null, null, null, 'active') b;
grant all on s126a_br to authenticated;
select t.as_user(t.u(1));
create temp table s126g as select public.admin_propose_agreement((select a from s126), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'weekly') g;
grant all on s126g to authenticated;
select t.as_user(t.u(2));
select public.company_respond_agreement((select g from s126g), true);
select public.company_set_agreement_routes((select g from s126g), array[t.u(126001)]);

select t.as_user(t.u(126001));
select t.raises('s126: route outside the agreement is refused', $$select public.agent_create_booking_request((select a from s126), (select b from s126a_br), t.u(126012), 'Sara', '+201003456711', 1, 'cash', 'key-s126-0000')$$, '23514');
create temp table s126r as select public.agent_create_booking_request((select a from s126), (select b from s126a_br), t.u(126011), 'Sara', '+201003456711', 3, 'cash', 'key-s126-0001') j;
grant all on s126r to authenticated;
-- last seats: trip has 3, all 3 taken, a second request must fail
select t.raises('s126: no seats left for a second request', $$select public.agent_create_booking_request((select a from s126), (select b from s126a_br), t.u(126011), 'Ali', '+201003456712', 1, 'cash', 'key-s126-0002')$$, '23514');
-- the agent cannot change a trip price
update public.trips set price = 1 where id = t.u(126011);
select t.as_admin();
select t.eq('s126: trip price unchanged after an agent update attempt', (select price from trips where id = t.u(126011)), 100::numeric);
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s126r))::uuid, true);
select t.as_user(t.u(126001));
select public.agent_record_cash_collection(((select j->>'request_id' from s126r))::uuid, 'RCPT-S126');

-- reports
select t.eq('s126: agent report gross', (select gross_sales from public.agent_my_report((select a from s126), current_date - 1, current_date + 1)), 300::numeric);
select t.eq('s126: agent report cash', (select cash_sales from public.agent_my_report((select a from s126), current_date - 1, current_date + 1)), 300::numeric);
select t.eq('s126: agent report commission 5%', (select commission_total from public.agent_my_report((select a from s126), current_date - 1, current_date + 1)), 15::numeric);
select t.raises('s126: range over a year refused', $$select * from public.agent_my_report((select a from s126), current_date - 400, current_date)$$, '22023');
select t.as_user(t.u(126002));
select t.raises('s126: another agent cannot read this report', $$select * from public.agent_my_report((select a from s126), current_date - 1, current_date + 1)$$, 'P0002');
select t.eq('s126: another agent sees none of these requests', (select count(*) from agent_booking_requests), 0::bigint);
select t.as_user(t.u(2));
select t.eq('s126: company report matches', (select gross_sales from public.company_agent_report(current_date - 1, current_date + 1) where agent_id = (select a from s126)), 300::numeric);
select t.as_user(t.u(7));
select t.eq('s126: company B report is empty', (select count(*) from public.company_agent_report(current_date - 1, current_date + 1)), 0::bigint);
select t.as_user(t.u(5));
select t.raises('s126: booking staff cannot read agent reports', $$select * from public.company_agent_report(current_date - 1, current_date + 1)$$, '42501');
select t.as_user(t.u(9));
select t.eq('s126: platform report sees the agent', (select count(*) >= 1 from public.platform_agent_report(current_date - 1, current_date + 1)), true);
select t.as_user(t.u(2));
select t.raises('s126: company cannot call the platform report', $$select * from public.platform_agent_report(current_date - 1, current_date + 1)$$, '42501');

-- a refund shows under refunds and voids the commission
select t.as_user(t.u(126001));
create temp table s126rf as select public.agent_create_refund_request(((select j->>'request_id' from s126r))::uuid, 'test') j;
grant all on s126rf to authenticated;
select t.as_user(t.u(2));
select public.company_decide_agent_refund(((select j->>'refund_id' from s126rf))::uuid, true);
select t.eq('s126: refund shows in the report', (select refunds_total from public.company_agent_report(current_date - 1, current_date + 1) where agent_id = (select a from s126)), 300::numeric);
select t.eq('s126: refunded sale earns no commission', (select commission_total from public.company_agent_report(current_date - 1, current_date + 1) where agent_id = (select a from s126)), 0::numeric);
