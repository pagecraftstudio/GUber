-- 121: agent money (0132): wallet ledger, prepaid reserve/capture/release, cash collection, confirmation, commission. Requires 01 fixtures + 0128..0132.
select t.as_admin();
delete from t.results where name like 's121: %';
insert into auth.users (id, email) values (t.u(121001), 's121owner@test.dev'), (t.u(121002), 's121sales@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(121001), t.u(101), 'S121 route', 'X', 'Y'), (t.u(121003), t.u(101), 'S121 other route', 'X', 'Z');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(121011), t.u(101), t.u(121001), t.u(225), t.u(234), now() + interval '320 day', now() + interval '320 day 1 hour', 110, 10, 'scheduled');
select t.as_user(t.u(1));
create temp table s121 as select public.admin_create_agent('S121 Agent', 's121owner@test.dev') a;
grant all on s121 to authenticated;
select public.admin_set_agent_status(a, 'active') from s121;
select t.as_user(t.u(121001));
create temp table s121b as select public.agent_save_branch((select a from s121), null, 'Tama', null, null, null, null, 'active') b;
grant all on s121b to authenticated;
select public.agent_add_user((select a from s121), 's121sales@test.dev', 'sales_agent');
select public.agent_set_user_branches((select a from s121), (select id from agent_users where user_id = t.u(121002)), array[(select b from s121b)]);
select t.as_user(t.u(1));
create temp table s121g as select public.admin_propose_agreement((select a from s121), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'weekly') g;
grant all on s121g to authenticated;
select t.as_user(t.u(2));
select public.company_respond_agreement((select g from s121g), true);
select public.company_set_agreement_routes((select g from s121g), array[t.u(121001)]);

-- wallet top-up
select t.as_user(t.u(121001));
select t.raises('s121: prepaid with no wallet', $$select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Ali', '+201002345671', 2, 'prepaid', 'key-s121-0001')$$, '23514');
select t.as_user(t.u(9));
select t.raises('s121: support cannot top up', $$select public.admin_wallet_topup((select a from s121), t.u(101), 1000, 'BANK-1', 'topup-s121-0001')$$, '42501');
select t.as_user(t.u(1));
select t.raises('s121: zero amount refused', $$select public.admin_wallet_topup((select a from s121), t.u(101), 0, 'BANK-1', 'topup-s121-0001')$$, '22023');
select t.raises('s121: no agreement with company B', $$select public.admin_wallet_topup((select a from s121), t.u(102), 1000, 'BANK-1', 'topup-s121-0001')$$, '23514');
select t.eq('s121: top up 1000', (select public.admin_wallet_topup((select a from s121), t.u(101), 1000, 'BANK-1', 'topup-s121-0001')->>'available_balance'), '1000.00');
select t.eq('s121: top up replay does not add twice', (select public.admin_wallet_topup((select a from s121), t.u(101), 1000, 'BANK-1', 'topup-s121-0001')->>'available_balance'), '1000.00');
select t.raises('s121: key reused with another amount', $$select public.admin_wallet_topup((select a from s121), t.u(101), 500, 'BANK-1', 'topup-s121-0001')$$, '23505');
select t.raises('s121: same bank reference twice', $$select public.admin_wallet_topup((select a from s121), t.u(101), 500, 'BANK-1', 'topup-s121-0002')$$, '23505');

-- prepaid: reserve at creation, capture at approval
select t.as_user(t.u(121002));
create temp table s121p as select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Ali Hassan', '+201002345671', 2, 'prepaid', 'key-s121-0010') j;
grant all on s121p to authenticated;
select t.as_admin();
select t.eq('s121: reserve moved 220 out of available', (select available_balance || '/' || reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), '780.00/220.00');
select t.eq('s121: one reserve row', (select count(*) from agent_wallet_transactions where request_id = ((select j->>'request_id' from s121p))::uuid and transaction_type = 'reserve'), 1::bigint);
select t.as_user(t.u(121002));
select t.raises('s121: not enough balance', $$select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Big', '+201002345672', 8, 'prepaid', 'key-s121-0011')$$, '23514');
select t.eq('s121: replay with same mode is fine', (select agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Ali Hassan', '+201002345671', 2, 'prepaid', 'key-s121-0010')->>'idempotent_replay'), 'true');
select t.raises('s121: replay with another mode', $$select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Ali Hassan', '+201002345671', 2, 'cash', 'key-s121-0010')$$, '23505');
select t.as_user(t.u(2));
select t.eq('s121: approval confirms a prepaid request', (select public.company_decide_agent_booking(((select j->>'request_id' from s121p))::uuid, true)->>'status'), 'confirmed');
select t.eq('s121: approve again is a no-op', (select public.company_decide_agent_booking(((select j->>'request_id' from s121p))::uuid, true)->>'already_decided'), 'true');
select t.as_admin();
select t.eq('s121: captured, nothing left reserved', (select available_balance || '/' || reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), '780.00/0.00');
select t.eq('s121: booking confirmed and paid', (select status || '/' || payment_status from bookings where id = ((select j->>'booking_id' from s121p))::uuid), 'confirmed/paid');
select t.eq('s121: tickets issued for 2 seats', (select count(*) from tickets where booking_id = ((select j->>'booking_id' from s121p))::uuid), 2::bigint);
select t.eq('s121: commission 5% of 220 = 11.00, rate snapshot', (select commission_amount || '/' || commission_rate || '/' || gross_total from agent_commission_entries where request_id = ((select j->>'request_id' from s121p))::uuid), '11.00/0.0500/220.00');
select t.eq('s121: payment record written', (select collection_mode || '/' || amount from agent_payment_records where request_id = ((select j->>'request_id' from s121p))::uuid), 'prepaid/220.00');
select t.eq('s121: ledger sums to the balances', (select sum(case transaction_type when 'topup' then amount when 'release' then 0 when 'refund' then amount else 0 end) - sum(case when transaction_type = 'capture' then amount else 0 end) from agent_wallet_transactions where wallet_id = (select id from agent_wallet_accounts where agent_id = (select a from s121))), 780.00::numeric);
select t.raises('s121: ledger row cannot be updated', $$update agent_wallet_transactions set amount = 1$$, '23514');
select t.raises('s121: ledger row cannot be deleted', $$delete from agent_wallet_transactions$$, '23514');
select t.as_user(t.u(121001));
select t.raises('s121: agent cannot cancel after payment', $$select public.agent_cancel_booking_request(((select j->>'request_id' from s121p))::uuid)$$, '23514');
select t.raises('s121: no direct wallet write', $$update agent_wallet_accounts set available_balance = 99999$$, '42501');
select t.eq('s121: agent sees its wallet', (select count(*) from agent_my_wallets((select a from s121))), 1::bigint);
select t.as_user(t.u(7));
select t.eq('s121: company B sees no wallets', (select count(*) from company_agent_wallets()), 0::bigint);
select t.eq('s121: company B sees no commission', (select count(*) from agent_commission_entries), 0::bigint);

-- company cancels the paid prepaid booking: full credit, commission voided
select t.as_user(t.u(2));
select t.passes('s121: company cancels the confirmed booking', $$select public.cancel_booking(((select j->>'booking_id' from s121p))::uuid, 'bus broke down')$$);
select t.as_admin();
select t.eq('s121: wallet credited back', (select available_balance || '/' || reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), '1000.00/0.00');
select t.eq('s121: commission voided', (select status from agent_commission_entries where request_id = ((select j->>'request_id' from s121p))::uuid), 'voided');
select t.eq('s121: request cancelled', (select status from agent_booking_requests where id = ((select j->>'request_id' from s121p))::uuid), 'cancelled');

-- prepaid: reject releases, expiry releases once
select t.as_user(t.u(121002));
create temp table s121q as select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Mona', '+201002345673', 3, 'prepaid', 'key-s121-0020') j;
grant all on s121q to authenticated;
select t.as_admin();
select t.eq('s121: 330 reserved', (select reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), 330.00::numeric);
select t.as_user(t.u(3));
select t.passes('s121: reject', $$select public.company_decide_agent_booking(((select j->>'request_id' from s121q))::uuid, false, 'no room')$$);
select t.as_admin();
select t.eq('s121: reject released the money', (select available_balance || '/' || reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), '1000.00/0.00');
select t.as_user(t.u(121002));
create temp table s121r as select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Hoda', '+201002345674', 1, 'prepaid', 'key-s121-0021') j;
select t.as_admin();
update agent_booking_requests set hold_expires_at = now() - interval '1 minute' where id = ((select j->>'request_id' from s121r))::uuid;
select t.eq('s121: job expires it', app_private.expire_agent_booking_requests()::bigint, 1::bigint);
select t.eq('s121: job again does nothing', app_private.expire_agent_booking_requests()::bigint, 0::bigint);
select t.eq('s121: expiry released once', (select available_balance || '/' || reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), '1000.00/0.00');
select t.eq('s121: one release row for it', (select count(*) from agent_wallet_transactions where request_id = ((select j->>'request_id' from s121r))::uuid and transaction_type = 'release'), 1::bigint);

-- cash: confirmed only when staff record the collection
select t.as_user(t.u(121002));
create temp table s121c as select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Sara', '+201002345675', 2, 'cash', 'key-s121-0030') j;
grant all on s121c to authenticated;
select t.raises('s121: cannot collect before approval', $$select public.agent_record_cash_collection(((select j->>'request_id' from s121c))::uuid, 'RCPT-1')$$, '23514');
select t.as_user(t.u(2));
select t.eq('s121: cash approval waits for payment', (select public.company_decide_agent_booking(((select j->>'request_id' from s121c))::uuid, true)->>'status'), 'approved_awaiting_payment');
select t.raises('s121: company cannot confirm by hand', $$select public.set_booking_status(((select j->>'booking_id' from s121c))::uuid, 'confirmed')$$, '23514');
select t.as_user(t.u(7));
select t.raises('s121: company B cannot record cash', $$select public.agent_record_cash_collection(((select j->>'request_id' from s121c))::uuid)$$, 'P0002');
select t.as_user(t.u(121002));
select t.eq('s121: staff records the cash', (select public.agent_record_cash_collection(((select j->>'request_id' from s121c))::uuid, 'RCPT-1')->>'status'), 'confirmed');
select t.eq('s121: recording again is a no-op', (select public.agent_record_cash_collection(((select j->>'request_id' from s121c))::uuid, 'RCPT-1')->>'already_recorded'), 'true');
select t.as_admin();
select t.eq('s121: cash booking confirmed with tickets', (select b.status || '/' || (select count(*) from tickets k where k.booking_id = b.id) from bookings b where b.id = ((select j->>'booking_id' from s121c))::uuid), 'confirmed/2');
select t.eq('s121: one payment, one commission', (select (select count(*) from agent_payment_records where request_id = ((select j->>'request_id' from s121c))::uuid) || '/' || (select count(*) from agent_commission_entries where request_id = ((select j->>'request_id' from s121c))::uuid)), '1/1');
select t.eq('s121: cash never touched the wallet', (select available_balance || '/' || reserved_balance from agent_wallet_accounts where agent_id = (select a from s121)), '1000.00/0.00');
select t.eq('s121: receipt kept', (select reference from agent_payment_records where request_id = ((select j->>'request_id' from s121c))::uuid), 'RCPT-1');

-- a rate change later does not touch the snapshot
select t.as_user(t.u(2));
select t.passes('s121: company changes the rate', $$select public.company_set_agreement_rate((select g from s121g), 0.08)$$);
select t.as_admin();
select t.eq('s121: old sale keeps its snapshot', (select commission_rate::text from agent_commission_entries where request_id = ((select j->>'request_id' from s121c))::uuid), '0.0500');

-- company cancels a paid cash booking: marked refund_due, commission voided
select t.as_user(t.u(2));
select t.passes('s121: company cancels the cash booking', $$select public.cancel_booking(((select j->>'booking_id' from s121c))::uuid, 'trip problem')$$);
select t.as_admin();
select t.eq('s121: cash marked refund_due', (select status from agent_payment_records where request_id = ((select j->>'request_id' from s121c))::uuid), 'refund_due');
select t.eq('s121: cash commission voided', (select status from agent_commission_entries where request_id = ((select j->>'request_id' from s121c))::uuid), 'voided');

-- expired cash request: collection answers expired
select t.as_user(t.u(121002));
create temp table s121d as select public.agent_create_booking_request((select a from s121), (select b from s121b), t.u(121011), 'Nour', '+201002345676', 1, 'cash', 'key-s121-0040') j;
grant all on s121d to authenticated;
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s121d))::uuid, true);
select t.as_admin();
update agent_booking_requests set hold_expires_at = now() - interval '1 minute' where id = ((select j->>'request_id' from s121d))::uuid;
select t.as_user(t.u(121002));
select t.eq('s121: late cash collection is expired, not confirmed', (select public.agent_record_cash_collection(((select j->>'request_id' from s121d))::uuid)->>'status'), 'expired');
select t.as_admin();
select t.eq('s121: seats freed', (select seats_booked::bigint from trips where id = t.u(121011)), 0::bigint);
select t.eq('s121: audit has confirmed and top-up rows', (select count(*) >= 3 from audit_logs where action in ('agent.booking_confirmed','agent.wallet_topup') and created_at > now() - interval '5 minutes'), true);
