-- 124: agent sellable trips + tickets (0135). Requires 01 fixtures + 0128..0135.
select t.as_admin();
delete from t.results where name like 's124: %';
insert into auth.users (id, email) values (t.u(124001), 's124owner@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(124001), t.u(101), 'S124 route', 'X', 'Y'), (t.u(124002), t.u(101), 'S124 other', 'X', 'Z');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(124011), t.u(101), t.u(124001), t.u(225), t.u(234), now() + interval '370 day', now() + interval '370 day 1 hour', 90, 5, 'scheduled'),
  (t.u(124012), t.u(101), t.u(124002), t.u(225), t.u(234), now() + interval '371 day', now() + interval '371 day 1 hour', 90, 5, 'scheduled');
select t.as_user(t.u(1));
create temp table s124 as select public.admin_create_agent('S124 Agent', 's124owner@test.dev') a;
grant all on s124 to authenticated;
select public.admin_set_agent_status(a, 'active') from s124;
select t.as_user(t.u(124001));
create temp table s124b as select public.agent_save_branch((select a from s124), null, 'Tama', null, null, null, null, 'active') b;
grant all on s124b to authenticated;
select t.eq('s124: no agreement, no sellable trips', (select count(*) from public.agent_sellable_trips((select a from s124))), 0::bigint);
select t.as_user(t.u(1));
create temp table s124g as select public.admin_propose_agreement((select a from s124), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'weekly') g;
grant all on s124g to authenticated;
select t.as_user(t.u(2));
select public.company_respond_agreement((select g from s124g), true);
select public.company_set_agreement_routes((select g from s124g), array[t.u(124001)]);
select t.as_user(t.u(124001));
select t.eq('s124: only trips on agreed routes', (select count(*) from public.agent_sellable_trips((select a from s124)) where trip_id in (t.u(124011), t.u(124012))), 1::bigint);
select t.eq('s124: free seats shown', (select free_seats from public.agent_sellable_trips((select a from s124)) where trip_id = t.u(124011)), 5);
select t.as_user(t.u(7));
select t.raises('s124: another person cannot list for this agent', $$select * from public.agent_sellable_trips((select a from s124))$$, 'P0002');
select t.as_user(t.u(124001));
create temp table s124r as select public.agent_create_booking_request((select a from s124), (select b from s124b), t.u(124011), 'Sara', '+201003456801', 2, 'cash', 'key-s124-0001') j;
grant all on s124r to authenticated;
select t.raises('s124: no tickets before payment', $$select * from public.agent_request_tickets(((select j->>'request_id' from s124r))::uuid)$$, '23514');
select t.as_user(t.u(2));
select public.company_decide_agent_booking(((select j->>'request_id' from s124r))::uuid, true);
select t.as_user(t.u(124001));
select public.agent_record_cash_collection(((select j->>'request_id' from s124r))::uuid, 'RCPT-S124');
select t.eq('s124: two tickets with QR', (select count(*) from public.agent_request_tickets(((select j->>'request_id' from s124r))::uuid) where qr_payload like 'MALAKY:TICKET:%'), 2::bigint);
select t.eq('s124: seats reduce free seats', (select free_seats from public.agent_sellable_trips((select a from s124)) where trip_id = t.u(124011)), 3);
select t.as_user(t.u(7));
select t.raises('s124: company B user cannot get tickets', $$select * from public.agent_request_tickets(((select j->>'request_id' from s124r))::uuid)$$, 'P0002');
