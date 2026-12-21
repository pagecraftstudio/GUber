-- 119: agent agreements (0130). Requires 01 fixtures + 0128 + 0130.
select t.as_admin();
delete from t.results where name like 's119: %';
insert into auth.users (id, email) values (t.u(119001), 's119owner@test.dev');
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(119001), t.u(101), 'S119 A route', 'X', 'Y'), (t.u(119002), t.u(101), 'S119 A route 2', 'X', 'Z'), (t.u(119003), t.u(102), 'S119 B route', 'X', 'Y');
select t.as_user(t.u(1));
create temp table s119 as select public.admin_create_agent('S119 Agent', 's119owner@test.dev') a;
grant all on s119 to authenticated;
select public.admin_set_agent_status(a, 'active') from s119;

-- propose
select t.raises('s119: support cannot propose', $$select t.as_user(t.u(9)); select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'monthly')$$, '42501');
select t.as_user(t.u(1));
select t.raises('s119: bad bounds (min > base)', $$select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.06, 0.10, array['cash'], 'monthly')$$, '23514');
select t.raises('s119: bad mode', $$select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['bitcoin'], 'monthly')$$, '23514');
select t.raises('s119: no modes', $$select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, '{}', 'monthly')$$, '23514');
select t.raises('s119: bad cycle', $$select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'daily')$$, '23514');
select t.raises('s119: unknown company', $$select public.admin_propose_agreement((select a from s119), gen_random_uuid(), 0.05, 0.02, 0.10, array['cash'], 'monthly')$$, 'P0002');
create temp table s119g as select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'monthly') g;
grant all on s119g to authenticated;
select t.raises('s119: one open agreement per agent and company', $$select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'monthly')$$, '23505');
select t.eq('s119: proposed with the base rate', (select status || '/' || commission_rate::text from agent_operator_agreements where id = (select g from s119g)), 'proposed/0.0500');

-- visibility: company A sees it, company B and a stranger do not; agent owner sees it
select t.as_user(t.u(2));
select t.eq('s119: company A owner sees the agreement', (select count(*) from agent_operator_agreements), 1::bigint);
select t.eq('s119: company list shows the agent name', (select agent_name from company_agent_agreements()), 'S119 Agent');
select t.as_user(t.u(7));
select t.eq('s119: company B sees nothing', (select count(*) from agent_operator_agreements), 0::bigint);
select t.eq('s119: company B list is empty', (select count(*) from company_agent_agreements()), 0::bigint);
select t.raises('s119: company B cannot answer it', $$select public.company_respond_agreement((select g from s119g), true)$$, 'P0002');
select t.as_user(t.u(119001));
select t.eq('s119: agent owner sees it', (select count(*) from agent_operator_agreements), 1::bigint);
select t.eq('s119: agent sees company name', (select company_name from agent_my_agreements((select a from s119))), 'Company A');
select t.raises('s119: agent cannot accept for the company', $$select public.company_respond_agreement((select g from s119g), true)$$, 'P0002');
select t.raises('s119: no direct update', $$update agent_operator_agreements set commission_rate = 0$$, '42501');

-- company answers
select t.as_user(t.u(5));
select t.raises('s119: booking staff has no agents.write', $$select public.company_respond_agreement((select g from s119g), true)$$, 'P0002');
select t.as_user(t.u(2));
select t.raises('s119: rate above max refused', $$select public.company_respond_agreement((select g from s119g), true, 0.20)$$, '23514');
select t.raises('s119: rate below min refused', $$select public.company_respond_agreement((select g from s119g), true, 0.01)$$, '23514');
select t.passes('s119: accept inside limits', $$select public.company_respond_agreement((select g from s119g), true, 0.07)$$);
select t.eq('s119: active at 0.07', (select status || '/' || commission_rate::text from agent_operator_agreements where id = (select g from s119g)), 'active/0.0700');
select t.raises('s119: cannot answer twice', $$select public.company_respond_agreement((select g from s119g), false)$$, '23514');
select t.passes('s119: change rate inside limits', $$select public.company_set_agreement_rate((select g from s119g), 0.03)$$);
select t.raises('s119: change rate outside limits', $$select public.company_set_agreement_rate((select g from s119g), 0.5)$$, '23514');

-- routes: only the company's own
select t.raises('s119: other company route refused', $$select public.company_set_agreement_routes((select g from s119g), array[t.u(119003)])$$, 'P0002');
select t.passes('s119: set own routes', $$select public.company_set_agreement_routes((select g from s119g), array[t.u(119001), t.u(119002)])$$);
select t.eq('s119: two routes stored', (select count(*) from agent_agreement_routes), 2::bigint);
select t.as_admin();
select t.eq('s119: sale allowed on an agreed route', app_private.agreement_allows_sale((select a from s119), t.u(101), t.u(119001)), true);
select t.as_admin();
select t.eq('s119: sale refused on another company route', app_private.agreement_allows_sale((select a from s119), t.u(102), t.u(119003)), false);
select t.as_user(t.u(2));
select t.passes('s119: shrink routes', $$select public.company_set_agreement_routes((select g from s119g), array[t.u(119001)])$$);
select t.as_admin();
select t.eq('s119: sale refused on a removed route', app_private.agreement_allows_sale((select a from s119), t.u(101), t.u(119002)), false);

-- limits cannot strand the rate; suspension sides
select t.as_user(t.u(1));
select t.raises('s119: new limits must contain the current rate', $$select public.admin_set_agreement_limits((select g from s119g), 0.05, 0.04, 0.10, array['cash'], 'weekly')$$, '23514');
select t.passes('s119: widen limits', $$select public.admin_set_agreement_limits((select g from s119g), 0.05, 0.01, 0.12, array['cash'], 'weekly')$$);
select t.passes('s119: platform suspends', $$select public.admin_set_agreement_status((select g from s119g), 'suspended')$$);
select t.as_admin();
select t.eq('s119: no sale while suspended', app_private.agreement_allows_sale((select a from s119), t.u(101), t.u(119001)), false);
select t.as_user(t.u(2));
select t.raises('s119: company cannot lift a platform suspension', $$select public.company_set_agreement_status((select g from s119g), 'active')$$, '23514');
select t.as_user(t.u(1));
select t.passes('s119: platform lifts it', $$select public.admin_set_agreement_status((select g from s119g), 'active')$$);
select t.as_user(t.u(2));
select t.passes('s119: company suspends', $$select public.company_set_agreement_status((select g from s119g), 'suspended')$$);
select t.as_user(t.u(1));
select t.raises('s119: platform cannot lift a company suspension', $$select public.admin_set_agreement_status((select g from s119g), 'active')$$, '23514');
select t.as_user(t.u(2));
select t.passes('s119: company terminates', $$select public.company_set_agreement_status((select g from s119g), 'terminated')$$);
select t.raises('s119: terminated is final', $$select public.company_set_agreement_status((select g from s119g), 'active')$$, '23514');
select t.raises('s119: closed agreement takes no routes', $$select public.company_set_agreement_routes((select g from s119g), array[t.u(119001)])$$, '23514');

-- decline path + new proposal allowed after close
select t.as_user(t.u(1));
create temp table s119h as select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'monthly') g;
grant all on s119h to authenticated;
select t.as_user(t.u(2));
select t.passes('s119: decline', $$select public.company_respond_agreement((select g from s119h), false)$$);
select t.eq('s119: declined', (select status from agent_operator_agreements where id = (select g from s119h)), 'declined');

-- suspended company cannot answer; suspended agent cannot sell
select t.as_user(t.u(1));
create temp table s119i as select public.admin_propose_agreement((select a from s119), t.u(101), 0.05, 0.02, 0.10, array['cash'], 'monthly') g;
grant all on s119i to authenticated;
select t.as_admin();
update companies set status = 'suspended', suspended_at = now() where id = t.u(101);
select t.as_user(t.u(2));
select t.raises('s119: suspended company cannot answer', $$select public.company_respond_agreement((select g from s119i), true)$$, 'P0002');
select t.as_admin();
update companies set status = 'active', suspended_at = null where id = t.u(101);
select t.as_user(t.u(2));
select t.passes('s119: accept again', $$select public.company_respond_agreement((select g from s119i), true)$$);
select t.passes('s119: routes again', $$select public.company_set_agreement_routes((select g from s119i), array[t.u(119001)])$$);
select t.as_user(t.u(1));
select t.passes('s119: suspend agent', $$select public.admin_set_agent_status((select a from s119), 'suspended')$$);
select t.as_admin();
select t.eq('s119: no sale when the agent is suspended', app_private.agreement_allows_sale((select a from s119), t.u(101), t.u(119001)), false);

select t.as_admin();
select t.eq('s119: audit rows written', (select count(*) >= 12 from audit_logs where action like 'agent.agreement%' and created_at > now() - interval '5 minutes'), true);
