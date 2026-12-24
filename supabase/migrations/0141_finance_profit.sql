-- 0141: company finance, Phase 3: profit per trip, bus and route.
--
-- Rules (one place, so the three views always agree and nothing is counted twice inside a view)
--  * Revenue = the Phase 1 cash-basis lines (refunds and agent commission already subtracted). Expenses = Phase 2 rows by spent_on, voids netted.
--  * Trip view: revenue and expenses that carry a trip. Route view: revenue's route; an expense's route is its trip's route if it has a trip, else the route it was entered with.
--    Bus view: revenue's bus is the bus of its trip; an expense's bus is its trip's bus if it has a trip, else the bus it was entered with.
--  * Whatever cannot be attributed in a view (shuttle money has no trip, an expense with no link, a subscription has no bus...) is returned as ONE row with entity_id null, never spread.
--    So in every view: sum(profit) = total revenue - total expenses of the period. Currencies are never mixed.
--  * Agent commission now carries its trip (it is read through the booking), so it lands on the trip, not only on the route. finance_revenue is unaffected (it groups by route).
-- ROLLBACK: drop function public.finance_profit(date, date, text); restore app_private.finance_revenue_lines from 0139 (commission trip_id back to null::uuid).
set search_path = public, extensions;

create or replace function app_private.finance_revenue_lines(p_company uuid, p_from date, p_to date)
returns table (occurred_at timestamptz, day date, source text, amount numeric, currency text, route_id uuid, trip_id uuid, ref text)
language sql stable security definer set search_path = '' as $$
  with tz as (select coalesce((select s.timezone from public.company_settings s where s.company_id = p_company), 'Africa/Cairo') z),
  lines as (
    select p.paid_at as occurred_at, 'booking'::text as source,
           case when p.kind = 'refund' then -p.amount else p.amount end as amount, p.currency::text as currency, t.route_id, b.trip_id, b.reference::text as ref
    from public.booking_payments p
    join public.bookings b on b.id = p.booking_id and b.company_id = p.company_id
    left join public.trips t on t.id = b.trip_id and t.company_id = b.company_id
    where p.company_id = p_company and p.status = 'succeeded'
    union all
    select s.paid_at, 'subscription', s.price, s.currency::text, rp.route_id, null::uuid, s.masar_id
    from public.route_subscriptions s
    left join public.route_plans rp on rp.id = s.plan_id and rp.company_id = s.company_id
    where s.company_id = p_company and s.paid_at is not null and s.price > 0
    union all
    select sp.collected_at, 'shuttle', case when sp.kind = 'void' then -sp.amount else sp.amount end,
           (select cs.currency::text from public.company_settings cs where cs.company_id = p_company), null::uuid, null::uuid, sp.method
    from public.shuttle_payments sp where sp.company_id = p_company
    union all
    select r.collected_at, 'agent', r.amount, r.currency, t.route_id, q.trip_id, r.reference
    from public.agent_payment_records r
    join public.agent_booking_requests q on q.id = r.request_id
    left join public.trips t on t.id = q.trip_id and t.company_id = q.company_id
    where r.company_id = p_company
    union all
    select f.refunded_at, 'agent_refund', -f.requested_amount,
           (select cs.currency::text from public.company_settings cs where cs.company_id = p_company), t.route_id, q.trip_id, null::text
    from public.agent_refund_requests f
    join public.agent_booking_requests q on q.id = f.request_id
    left join public.trips t on t.id = q.trip_id and t.company_id = q.company_id
    where f.company_id = p_company and f.status = 'completed' and f.refunded_at is not null
    union all
    select c.created_at, 'agent_commission', -c.commission_amount, c.currency, t.route_id, b.trip_id, null::text
    from public.agent_commission_entries c
    left join public.bookings b on b.id = c.booking_id and b.company_id = c.company_id
    left join public.trips t on t.id = b.trip_id and t.company_id = b.company_id
    where c.company_id = p_company and c.status = 'earned'
  )
  select l.occurred_at, (l.occurred_at at time zone (select z from tz))::date, l.source, l.amount, l.currency, l.route_id, l.trip_id, l.ref
  from lines l
  where (l.occurred_at at time zone (select z from tz))::date between p_from and p_to
$$;
revoke all on function app_private.finance_revenue_lines(uuid, date, date) from public, anon, authenticated;

create function public.finance_profit(p_from date, p_to date, p_by text)
returns table (entity_id uuid, label text, currency text, revenue numeric, expenses numeric, profit numeric)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.read'); v_tz text;
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  if p_by is null or p_by not in ('trip', 'bus', 'route') then raise exception 'invalid grouping' using errcode = '22023'; end if;
  select coalesce((select s.timezone from public.company_settings s where s.company_id = v_co), 'Africa/Cairo') into v_tz;
  return query
  with rv as (
    select case p_by when 'trip' then l.trip_id when 'route' then l.route_id
                     else (select t.bus_id from public.trips t where t.id = l.trip_id and t.company_id = v_co) end as k, l.currency as cur, l.amount as a
    from app_private.finance_revenue_lines(v_co, p_from, p_to) l),
  ex as (
    select case p_by when 'trip' then e.trip_id when 'route' then coalesce(t.route_id, e.route_id) else coalesce(t.bus_id, e.bus_id) end as k,
           e.currency::text as cur, case when e.kind = 'reversal' then -e.amount else e.amount end as a
    from public.expenses e left join public.trips t on t.id = e.trip_id and t.company_id = e.company_id
    where e.company_id = v_co and e.spent_on between p_from and p_to),
  g as (
    select k, cur, sum(r) as r, sum(x) as x from (select k, cur, a as r, 0::numeric as x from rv union all select k, cur, 0::numeric, a from ex) u group by k, cur)
  select g.k,
         case when g.k is null then null else case p_by
           when 'route' then (select r.name::text from public.routes r where r.id = g.k and r.company_id = v_co)
           when 'bus' then (select b.plate_number::text from public.buses b where b.id = g.k and b.company_id = v_co)
           else (select rt.name::text || ' ' || to_char(tr.departure_at at time zone v_tz, 'YYYY-MM-DD HH24:MI') from public.trips tr join public.routes rt on rt.id = tr.route_id and rt.company_id = tr.company_id where tr.id = g.k and tr.company_id = v_co) end end,
         g.cur, g.r, g.x, g.r - g.x
  from g;
end $$;
revoke all on function public.finance_profit(date, date, text) from public, anon;
grant execute on function public.finance_profit(date, date, text) to authenticated;
