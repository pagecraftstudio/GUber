-- 0137: sales agents, phase 6. Reports for the agent, the company and MALAKY from the same money tables (no new data).
-- WHAT: app_private.agent_report (one query), agent_my_report(agent, from, to), company_agent_report(from, to), platform_agent_report(from, to).
-- RULES: grouped per agent and company over a Cairo-date range (at most 366 days). Sales = payment records collected in the range (a later refund
--   shows under refunds, not as a deleted sale). Commission = earned entries only (refunded sales are voided). Scope is derived from the session:
--   agent -> agent.reports.read on its own agent id; company -> agents.read on its own companies; platform -> any active platform user.
-- ROLLBACK: drop the four functions.
set search_path = public, extensions;

create function app_private.agent_report(p_agent uuid, p_companies uuid[], p_from date, p_to date) returns table (agent_id uuid, agent_name text, company_id uuid, company_name text,
  sales_count bigint, gross_sales numeric, refunds_total numeric, cash_sales numeric, prepaid_sales numeric, commission_total numeric)
language plpgsql stable security definer set search_path = '' as $$
declare v_from timestamptz; v_to timestamptz;
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid date range' using errcode = '22023'; end if;
  v_from := (p_from::timestamp at time zone 'Africa/Cairo'); v_to := ((p_to + 1)::timestamp at time zone 'Africa/Cairo');
  return query
    select g.id, g.name::text, c.id, c.name::text, count(p.id), coalesce(sum(p.amount), 0), coalesce(sum(p.amount) filter (where p.status = 'refunded'), 0),
           coalesce(sum(p.amount) filter (where p.collection_mode = 'cash'), 0), coalesce(sum(p.amount) filter (where p.collection_mode = 'prepaid'), 0),
           coalesce((select sum(e.commission_amount) from public.agent_commission_entries e where e.agent_id = g.id and e.company_id = c.id and e.status = 'earned'
                       and e.created_at >= v_from and e.created_at < v_to), 0)
      from public.agent_payment_records p join public.agents g on g.id = p.agent_id join public.companies c on c.id = p.company_id
     where (p_agent is null or p.agent_id = p_agent) and (p_companies is null or p.company_id = any (p_companies)) and p.collected_at >= v_from and p.collected_at < v_to
     group by g.id, g.name, c.id, c.name order by gross_sales desc, g.name;
end $$;
revoke all on function app_private.agent_report(uuid, uuid[], date, date) from public, anon, authenticated;

create function public.agent_my_report(p_agent uuid, p_from date, p_to date) returns table (agent_id uuid, agent_name text, company_id uuid, company_name text,
  sales_count bigint, gross_sales numeric, refunds_total numeric, cash_sales numeric, prepaid_sales numeric, commission_total numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if not app_private.has_agent_permission(p_agent, 'agent.reports.read') then raise exception 'agent not found' using errcode = 'P0002'; end if;
  return query select * from app_private.agent_report(p_agent, null, p_from, p_to);
end $$;

create function public.company_agent_report(p_from date, p_to date) returns table (agent_id uuid, agent_name text, company_id uuid, company_name text,
  sales_count bigint, gross_sales numeric, refunds_total numeric, cash_sales numeric, prepaid_sales numeric, commission_total numeric)
language plpgsql stable security definer set search_path = '' as $$
declare v uuid[];
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select coalesce(array_agg(c), '{}') into v from app_private.current_company_ids() c where app_private.has_permission(c, 'agents.read');
  if cardinality(v) = 0 then raise exception 'forbidden' using errcode = '42501'; end if;
  return query select * from app_private.agent_report(null, v, p_from, p_to);
end $$;

create function public.platform_agent_report(p_from date, p_to date) returns table (agent_id uuid, agent_name text, company_id uuid, company_name text,
  sales_count bigint, gross_sales numeric, refunds_total numeric, cash_sales numeric, prepaid_sales numeric, commission_total numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null or not app_private.is_platform_user() then raise exception 'forbidden' using errcode = '42501'; end if;
  return query select * from app_private.agent_report(null, null, p_from, p_to);
end $$;

revoke all on function public.agent_my_report(uuid, date, date), public.company_agent_report(date, date), public.platform_agent_report(date, date) from public, anon;
grant execute on function public.agent_my_report(uuid, date, date), public.company_agent_report(date, date), public.platform_agent_report(date, date) to authenticated;
