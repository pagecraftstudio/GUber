-- 122: agent settlements (0133). Requires 01 fixtures + 0128..0133.
select t.as_admin();
delete from t.results where name like 's122: %';
insert into auth.users (id, email) values (t.u(122001), 's122owner@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(122001), t.u(101), 'S122 route', 'X', 'Y');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(122011), t.u(101), t.u(122001), t.u(225), t.u(234), now() + interval '340 day', now() + interval '340 day 1 hour', 110, 10, 'scheduled'),
  (t.u(122012), t.u(101), t.u(122001), t.u(225), t.u(234), now() + interval '341 day', now() + interval '341 day 1 hour', 110, 10, 'scheduled');
select t.as_user(t.u(1));
create temp table s122 as select public.admin_create_agent('S122 Agent', 's122owner@test.dev') a;
grant all on s122 to authenticated;
select public.admin_set_agent_status(a, 'active') from s122;
select t.as_user(t.u(122001));
create temp table s122b as select public.agent_save_branch((select a from s122), null, 'Tama', null, null, null, null, 'active') b;
grant all on s122b to authenticated;
select t.as_user(t.u(1));
create temp table s122g as select public.admin_propose_agreement((select a from s122), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'weekly') g;
grant all on s122g to authenticated;
select t.as_user(t.u(2));
select public.company_respond_agreement((select g from s122g), true);
select public.company_set_agreement_routes((select g from s122g), array[t.u(122001)]);
select t.as_user(t.u(1));
select public.admin_wallet_topup((select a from s122), t.u(101), 500, 'BANK-S122', 'topup-s122-0001');

-- two sales: cash 2 seats (220) and prepaid 1 seat (110)
select t.as_user(t.u(122001));
create temp table s122c as select public.agent_create_booking_request((select a from s122), (select b from s122b), t.u(122011), 'Sara', '+201003456781', 2, 'cash', 'key-s122-0001') j;
create temp table s122p as select public.agent_create_booking_request((select a from s122), (select b from s122b), t.u(122011), 'Ali', '+201003456782', 1, 'prepaid', 'key-s122-0002') j;
grant all on s122c, s122p to authenticated;
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s122c))::uuid, true);
select public.company_decide_agent_booking(((select j->>'request_id' from s122p))::uuid, true);
select t.as_user(t.u(122001));
select public.agent_record_cash_collection(((select j->>'request_id' from s122c))::uuid, 'RCPT-S122');
-- a third sale on another trip that has NOT departed: must stay out
create temp table s122f as select public.agent_create_booking_request((select a from s122), (select b from s122b), t.u(122012), 'Future', '+201003456783', 1, 'cash', 'key-s122-0003') j;
grant all on s122f to authenticated;
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s122f))::uuid, true);
select t.as_user(t.u(122001));
select public.agent_record_cash_collection(((select j->>'request_id' from s122f))::uuid);
-- time travel: first trip departed, sales made 3 days ago
select t.as_admin();
update trips set departure_at = now() - interval '2 day', arrival_at = now() - interval '2 day' + interval '1 hour' where id = t.u(122011);
update agent_commission_entries set created_at = now() - interval '3 day';

select t.as_user(t.u(5));
select t.raises('s122: booking staff cannot settle', $$select public.company_create_agent_settlement((select g from s122g), current_date - 10, current_date - 1)$$, 'P0002');
select t.as_user(t.u(7));
select t.raises('s122: company B cannot settle', $$select public.company_create_agent_settlement((select g from s122g), current_date - 10, current_date - 1)$$, 'P0002');
select t.as_user(t.u(2));
select t.raises('s122: period must be finished', $$select public.company_create_agent_settlement((select g from s122g), current_date - 10, current_date + 1)$$, '22023');
select t.raises('s122: period too long', $$select public.company_create_agent_settlement((select g from s122g), current_date - 200, current_date - 1)$$, '22023');
select t.raises('s122: empty period', $$select public.company_create_agent_settlement((select g from s122g), current_date - 40, current_date - 30)$$, '22023');
create temp table s122s as select public.company_create_agent_settlement((select g from s122g), current_date - 10, current_date - 1) j;
grant all on s122s to authenticated;
select t.eq('s122: two departed sales, future one stays out', (select j->>'items' from s122s), '2');
select t.eq('s122: gross 330 commission 16.50 net 203.50', (select j->>'gross_sales' || '/' || (j->>'commission_total') || '/' || (j->>'operator_net_due') from s122s), '330.00/16.50/203.50');
select t.as_admin();
select t.eq('s122: cash item 209.00 and prepaid item -5.50', (select string_agg(collection_mode || ':' || operator_amount, ',' order by collection_mode) from agent_settlement_items), 'cash:209.00,prepaid:-5.50');
select t.as_user(t.u(2));
select t.raises('s122: overlapping period refused', $$select public.company_create_agent_settlement((select g from s122g), current_date - 5, current_date - 1)$$, '23514');
select t.raises('s122: cannot pay a draft', $$select public.company_record_settlement_payment(((select j->>'settlement_id' from s122s))::uuid, 'TR-1', 203.50)$$, '23514');

-- a sale in a draft leaves it when the booking is cancelled
select t.passes('s122: company cancels a booking that sits in the draft', $$select public.cancel_booking(((select j->>'booking_id' from s122p))::uuid, 'oops')$$);
select t.eq('s122: draft shrank to the cash sale', (select operator_net_due::text from agent_settlements where id = ((select j->>'settlement_id' from s122s))::uuid), '209.00');

select t.eq('s122: close', (select public.company_close_agent_settlement(((select j->>'settlement_id' from s122s))::uuid)->>'status'), 'closed');
select t.eq('s122: close again is a no-op', (select public.company_close_agent_settlement(((select j->>'settlement_id' from s122s))::uuid)->>'already_closed'), 'true');
select t.as_admin();
select t.raises('s122: closed settlement cannot change', $$update agent_settlements set operator_net_due = 1 where id = ((select j->>'settlement_id' from s122s))::uuid$$, '23514');
select t.raises('s122: closed items cannot be deleted', $$delete from agent_settlement_items$$, '23514');
select t.as_user(t.u(2));
select t.raises('s122: closed settlement cannot be cancelled', $$select public.company_cancel_agent_settlement(((select j->>'settlement_id' from s122s))::uuid)$$, '23514');
select t.raises('s122: a settled sale cannot be cancelled by hand', $$select public.cancel_booking(((select j->>'booking_id' from s122c))::uuid, 'late')$$, '23514');
select t.raises('s122: payment needs the exact amount', $$select public.company_record_settlement_payment(((select j->>'settlement_id' from s122s))::uuid, 'TR-1', 100)$$, '22023');
select t.raises('s122: payment needs a reference', $$select public.company_record_settlement_payment(((select j->>'settlement_id' from s122s))::uuid, ' ', 209)$$, '22023');
select t.eq('s122: payment recorded', (select public.company_record_settlement_payment(((select j->>'settlement_id' from s122s))::uuid, 'TR-1', 209)->>'status'), 'settled');
select t.eq('s122: same payment again is a no-op', (select public.company_record_settlement_payment(((select j->>'settlement_id' from s122s))::uuid, 'TR-1', 209)->>'already_recorded'), 'true');
select t.raises('s122: other reference refused', $$select public.company_record_settlement_payment(((select j->>'settlement_id' from s122s))::uuid, 'TR-2', 209)$$, '23505');
select t.as_admin();
select t.raises('s122: settled settlement cannot change', $$update agent_settlements set amount_settled = 1 where id = ((select j->>'settlement_id' from s122s))::uuid$$, '23514');

-- the same sale is never settled twice
select t.as_user(t.u(2));
select t.raises('s122: nothing left to settle', $$select public.company_create_agent_settlement((select g from s122g), current_date - 40, current_date - 11)$$, '22023');
select t.as_admin();
select t.eq('s122: entry belongs to one item only', (select count(*) from (select commission_entry_id from agent_settlement_items group by 1 having count(*) > 1) x), 0::bigint);

-- a cancelled draft frees its sales
select t.as_admin();
update agent_commission_entries set created_at = now() - interval '20 day' where request_id = ((select j->>'request_id' from s122f))::uuid;
update trips set departure_at = now() - interval '19 day', arrival_at = now() - interval '19 day' + interval '1 hour' where id = t.u(122012);
select t.as_user(t.u(2));
create temp table s122d as select public.company_create_agent_settlement((select g from s122g), current_date - 25, current_date - 15) j;
grant all on s122d to authenticated;
select t.eq('s122: second settlement takes the late sale', (select j->>'items' from s122d), '1');
select t.eq('s122: cancel the draft', (select public.company_cancel_agent_settlement(((select j->>'settlement_id' from s122d))::uuid, 'wrong period')->>'status'), 'cancelled');
select t.eq('s122: cancel twice is a no-op', (select public.company_cancel_agent_settlement(((select j->>'settlement_id' from s122d))::uuid)->>'already_cancelled'), 'true');
select t.eq('s122: the sale can be settled again', (select public.company_create_agent_settlement((select g from s122g), current_date - 25, current_date - 15)->>'items'), '1');

-- reads
select t.eq('s122: company lists its settlements', (select count(*) from company_agent_settlements()), 3::bigint);
select t.eq('s122: lines of the paid settlement', (select count(*) from agent_settlement_lines(((select j->>'settlement_id' from s122s))::uuid)), 1::bigint);
select t.as_user(t.u(7));
select t.eq('s122: company B sees no settlements', (select count(*) from company_agent_settlements()), 0::bigint);
select t.eq('s122: company B sees no items', (select count(*) from agent_settlement_items), 0::bigint);
select t.raises('s122: company B cannot read the lines', $$select * from agent_settlement_lines(((select j->>'settlement_id' from s122s))::uuid)$$, 'P0002');
select t.as_user(t.u(122001));
select t.eq('s122: agent sees its settled statement only', (select count(*) from agent_my_settlements((select a from s122))), 2::bigint);
select t.raises('s122: no direct write', $$update agent_settlements set status = 'settled'$$, '42501');
select t.as_user(t.u(1));
select t.eq('s122: platform can read', (select count(*) from agent_settlements) >= 3, true);
select t.as_admin();
select t.eq('s122: audit trail written', (select count(*) >= 5 from audit_logs where action like 'agent.settlement_%' and created_at > now() - interval '5 minutes'), true);
