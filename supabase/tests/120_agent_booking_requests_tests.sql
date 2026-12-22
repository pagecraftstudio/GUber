-- 120: agent booking requests (0131). Requires 01 fixtures + 0128 + 0130 + 0131.
select t.as_admin();
delete from t.results where name like 's120: %';
insert into auth.users (id, email) values (t.u(120001), 's120owner@test.dev'), (t.u(120002), 's120sales@test.dev'), (t.u(120003), 's120other@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(120001), t.u(101), 'S120 A route', 'X', 'Y'), (t.u(120003), t.u(102), 'S120 B route', 'X', 'Y');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(120011), t.u(101), t.u(120001), t.u(225), t.u(234), now() + interval '300 day', now() + interval '300 day 1 hour', 100, 10, 'scheduled'),
  (t.u(120012), t.u(102), t.u(120003), null, null, now() + interval '300 day', now() + interval '300 day 1 hour', 100, 10, 'draft');
select t.as_user(t.u(1));
create temp table s120 as select public.admin_create_agent('S120 Agent', 's120owner@test.dev') a;
grant all on s120 to authenticated;
select public.admin_set_agent_status(a, 'active') from s120;
select t.as_user(t.u(120001));
create temp table s120b as select public.agent_save_branch((select a from s120), null, 'Tama', null, null, null, null, 'active') b;
grant all on s120b to authenticated;
select public.agent_add_user((select a from s120), 's120sales@test.dev', 'sales_agent');
select public.agent_add_user((select a from s120), 's120other@test.dev', 'sales_agent');
select public.agent_set_user_branches((select a from s120), (select id from agent_users where user_id = t.u(120002)), array[(select b from s120b)]);
-- agreement: propose, accept, route
select t.as_user(t.u(1));
create temp table s120g as select public.admin_propose_agreement((select a from s120), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'weekly') g;
grant all on s120g to authenticated;
select t.as_user(t.u(2));
select public.company_respond_agreement((select g from s120g), true);
select public.company_set_agreement_routes((select g from s120g), array[t.u(120001)]);

-- create
select t.as_user(t.u(120002));
create temp table s120r as select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali Hassan', '+201001234567', 2, 'cash', 'key-s120-0001') j;
grant all on s120r to authenticated;
select t.eq('s120: request is pending approval', (select j->>'status' from s120r), 'pending_approval');
select t.as_admin();
select t.eq('s120: booking is pending, source agent', (select status || '/' || source from bookings where id = ((select j->>'booking_id' from s120r))::uuid), 'pending/agent');
select t.eq('s120: seats are held', (select seats_booked::bigint from trips where id = t.u(120011)), 2::bigint);
select t.eq('s120: hold is about 30 minutes', (select hold_expires_at between now() + interval '29 minutes' and now() + interval '31 minutes' from agent_booking_requests where id = ((select j->>'request_id' from s120r))::uuid), true);
select t.as_user(t.u(120002));
select t.eq('s120: replay returns the same request', (select agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali Hassan', '+201001234567', 2, 'cash', 'key-s120-0001')->>'idempotent_replay'), 'true');
select t.raises('s120: same key, other seats', $$select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali Hassan', '+201001234567', 3, 'cash', 'key-s120-0001')$$, '23505');
select t.as_admin();
select t.eq('s120: replay made no second hold', (select seats_booked::bigint from trips where id = t.u(120011)), 2::bigint);
select t.as_user(t.u(120002));
select t.raises('s120: short key refused', $$select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali', '+201001234567', 1, 'cash', 'short')$$, '22023');
select t.raises('s120: too many seats', $$select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali', '+201001234567', 50, 'cash', 'key-s120-0002')$$, '23514');
select t.raises('s120: other company trip has no agreement', $$select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120012), 'Ali', '+201001234567', 1, 'cash', 'key-s120-0003')$$, '23514');
select t.as_user(t.u(120003));
select t.raises('s120: staff outside the branch', $$select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali', '+201001234567', 1, 'cash', 'key-s120-0004')$$, 'P0002');
select t.as_user(t.u(7));
select t.raises('s120: company B user is not an agent', $$select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Ali', '+201001234567', 1, 'cash', 'key-s120-0005')$$, 'P0002');
select t.eq('s120: company B sees no requests', (select count(*) from agent_booking_requests), 0::bigint);
select t.eq('s120: company B queue empty', (select count(*) from company_agent_booking_requests()), 0::bigint);
select t.raises('s120: company B cannot decide', $$select public.company_decide_agent_booking(((select j->>'request_id' from s120r))::uuid, true)$$, 'P0002');

-- company decision
select t.as_user(t.u(5));
select t.raises('s120: booking staff cannot decide', $$select public.company_decide_agent_booking(((select j->>'request_id' from s120r))::uuid, true)$$, 'P0002');
select t.as_user(t.u(2));
select t.eq('s120: company A sees the request', (select count(*) from company_agent_booking_requests()), 1::bigint);
select t.raises('s120: reject needs a reason', $$select public.company_decide_agent_booking(((select j->>'request_id' from s120r))::uuid, false)$$, '22023');
select t.raises('s120: staff cannot confirm an agent booking by hand', $$select public.set_booking_status(((select j->>'booking_id' from s120r))::uuid, 'confirmed')$$, '23514');
select t.eq('s120: approve', (select public.company_decide_agent_booking(((select j->>'request_id' from s120r))::uuid, true)->>'status'), 'approved_awaiting_payment');
select t.eq('s120: approve again is a no-op', (select public.company_decide_agent_booking(((select j->>'request_id' from s120r))::uuid, true)->>'already_decided'), 'true');
select t.raises('s120: cannot reject after approval', $$select public.company_decide_agent_booking(((select j->>'request_id' from s120r))::uuid, false, 'x')$$, '23514');
select t.as_admin();
select t.eq('s120: approval restarted the hold', (select hold_expires_at > now() + interval '29 minutes' and approver_type = 'company' from agent_booking_requests where id = ((select j->>'request_id' from s120r))::uuid), true);

-- agent cancel
select t.as_user(t.u(120002));
select t.raises('s120: sales agent cannot cancel', $$select public.agent_cancel_booking_request(((select j->>'request_id' from s120r))::uuid)$$, 'P0002');
select t.as_user(t.u(120001));
select t.eq('s120: owner cancels', (select public.agent_cancel_booking_request(((select j->>'request_id' from s120r))::uuid, 'client left')->>'status'), 'cancelled');
select t.eq('s120: cancel twice is a no-op', (select public.agent_cancel_booking_request(((select j->>'request_id' from s120r))::uuid)->>'already_cancelled'), 'true');
select t.as_admin();
select t.eq('s120: cancel released the seats once', (select seats_booked::bigint from trips where id = t.u(120011)), 0::bigint);

-- reject releases the seats
select t.as_user(t.u(120001));
create temp table s120x as select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Mona', '+201001234568', 3, 'cash', 'key-s120-0010') j;
grant all on s120x to authenticated;
select t.as_user(t.u(3));
select t.eq('s120: manager rejects with reason', (select public.company_decide_agent_booking(((select j->>'request_id' from s120x))::uuid, false, 'bus is full')->>'status'), 'rejected');
select t.as_admin();
select t.eq('s120: reject released the seats', (select seats_booked::bigint from trips where id = t.u(120011)), 0::bigint);

-- expiry: once, and a late approval never revives
select t.as_user(t.u(120001));
create temp table s120e as select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Sara', '+201001234569', 4, 'cash', 'key-s120-0020') j;
grant all on s120e to authenticated;
select t.as_admin();
update agent_booking_requests set hold_expires_at = now() - interval '1 minute' where id = ((select j->>'request_id' from s120e))::uuid;
select t.as_user(t.u(2));
select t.eq('s120: late approval does not revive', (select public.company_decide_agent_booking(((select j->>'request_id' from s120e))::uuid, true)->>'status'), 'expired');
select t.as_admin();
select t.eq('s120: expiry released the seats', (select seats_booked::bigint from trips where id = t.u(120011)), 0::bigint);
select t.as_user(t.u(120001));
create temp table s120f as select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Hoda', '+201001234570', 1, 'cash', 'key-s120-0021') j;
grant all on s120f to authenticated;
select t.as_admin();
update agent_booking_requests set hold_expires_at = now() - interval '1 minute' where id = ((select j->>'request_id' from s120f))::uuid;
select t.as_admin();
select t.eq('s120: job expires one', app_private.expire_agent_booking_requests()::bigint, 1::bigint);
select t.eq('s120: job runs once only', app_private.expire_agent_booking_requests()::bigint, 0::bigint);
select t.eq('s120: expired booking is cancelled', (select b.status from bookings b join agent_booking_requests r on r.booking_id = b.id where r.id = ((select j->>'request_id' from s120f))::uuid), 'cancelled');
select t.eq('s120: seats back after the job', (select seats_booked::bigint from trips where id = t.u(120011)), 0::bigint);

-- MALAKY path: separate permission, 10 minutes of silence, reason
select t.as_user(t.u(120001));
create temp table s120p as select public.agent_create_booking_request((select a from s120), (select b from s120b), t.u(120011), 'Nada', '+201001234571', 1, 'cash', 'key-s120-0030') j;
grant all on s120p to authenticated;
select t.as_user(t.u(1));
select t.raises('s120: super admin without the flag cannot decide', $$select public.platform_decide_agent_booking(((select j->>'request_id' from s120p))::uuid, true, 'x')$$, '42501');
select t.as_user(t.u(9));
select t.raises('s120: support cannot grant the flag', $$select public.admin_set_platform_approver(t.u(9), true)$$, '42501');
select t.as_user(t.u(1));
select t.passes('s120: super admin grants the flag', $$select public.admin_set_platform_approver(t.u(9), true)$$);
select t.as_user(t.u(9));
select t.raises('s120: too early for MALAKY', $$select public.platform_decide_agent_booking(((select j->>'request_id' from s120p))::uuid, true, 'company silent')$$, '23514');
select t.as_admin();
update agent_booking_requests set created_at = now() - interval '11 minutes' where id = ((select j->>'request_id' from s120p))::uuid;
select t.as_user(t.u(9));
select t.eq('s120: queue shows it', (select count(*) from platform_agent_booking_queue()), 1::bigint);
select t.raises('s120: MALAKY needs a reason', $$select public.platform_decide_agent_booking(((select j->>'request_id' from s120p))::uuid, true)$$, '42883');
select t.raises('s120: empty reason refused', $$select public.platform_decide_agent_booking(((select j->>'request_id' from s120p))::uuid, true, '  ')$$, '22023');
select t.eq('s120: MALAKY approves', (select public.platform_decide_agent_booking(((select j->>'request_id' from s120p))::uuid, true, 'company silent 11 min')->>'status'), 'approved_awaiting_payment');
select t.as_admin();
select t.eq('s120: decided by platform', (select approver_type from agent_booking_requests where id = ((select j->>'request_id' from s120p))::uuid), 'platform');
select t.as_user(t.u(1));
select t.passes('s120: flag removed', $$select public.admin_set_platform_approver(t.u(9), false)$$);
select t.as_user(t.u(9));
select t.raises('s120: removed approver is refused', $$select public.platform_decide_agent_booking(((select j->>'request_id' from s120p))::uuid, true, 'x')$$, '42501');

-- company cancels the booking by hand: the request closes
select t.as_user(t.u(2));
select t.passes('s120: company cancels the booking', $$select public.cancel_booking(((select j->>'booking_id' from s120p))::uuid, 'manual')$$);
select t.as_admin();
select t.eq('s120: request followed the booking', (select status from agent_booking_requests where id = ((select j->>'request_id' from s120p))::uuid), 'cancelled');

-- tables are closed to direct writes
select t.as_user(t.u(120001));
select t.raises('s120: no direct insert', $$insert into agent_booking_requests (agent_id, branch_id, agent_user_id, company_id, agreement_id, trip_id, booking_id, hold_expires_at, idempotency_key) values (gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), now(), 'abcdefgh')$$, '42501');
select t.raises('s120: no direct update', $$update agent_booking_requests set status = 'confirmed'$$, '42501');
select t.raises('s120: events are append-only', $$update agent_booking_request_events set reason = 'x'$$, '42501');
select t.eq('s120: agent sees its own requests', (select count(*) from agent_my_booking_requests((select a from s120))), 5::bigint);
select t.as_admin();
select t.eq('s120: events recorded', (select count(*) >= 12 from agent_booking_request_events), true);
select t.eq('s120: audit rows written', (select count(*) >= 8 from audit_logs where action like 'agent.booking%' and created_at > now() - interval '5 minutes'), true);
