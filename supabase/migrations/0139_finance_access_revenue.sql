-- 0139: company finance, Phase 1b: access (plan flag, permissions, accountant role) and the revenue rollup (read only).
--
-- Decisions (owner, 2026-12-24)
--  * Finance is a plan feature: boolean entitlement feature_finance. No live subscription or flag off = no finance, for every role.
--    Seeded true for plans coded professional and enterprise; the platform admin changes it per plan like any entitlement.
--  * Permissions finance.read / finance.write / finance.close / finance.export. owner: all. manager: read, write, export (not close).
--    New role 'accountant': all four finance permissions plus read-only bookings/trips/routes/buses/drivers. No settings, users or website.
--  * Every finance RPC requires (permission AND feature) for the company; the company comes from the caller's memberships, never from input.
--  * Revenue is CASH BASIS (recognised when money moves; subscriptions when paid), in each company's own currency per row (no conversion).
--    It is READ from existing sources, nothing is copied:
--      booking  = booking_payments ledger (0138): payment/opening +, refund -, dated paid_at, route via the booking's trip
--      subscription = route_subscriptions with paid_at (price at paid_at), route via the plan
--      shuttle  = shuttle_payments: collect +, void - (dated collected_at; route unknown, shown as no route)
--      agent    = agent_payment_records collected + at collected_at; completed agent refunds - at refunded_at; earned commission - at created_at
--  * Days are cut in the company's own timezone (company_settings.timezone).
--  * Range is capped at 366 days per call.
--
-- ROLLBACK: drop function public.finance_revenue(date,date), public.my_finance_access(), app_private.finance_revenue_lines(uuid,date,date),
--   app_private.finance_can(uuid,text), app_private.has_feature(uuid,text);
--   delete role_permissions for the finance.* keys and the accountant role; delete from roles where key='accountant' (only if no company_users use it);
--   delete from permissions where module='finance'; delete from plan_entitlements where key='feature_finance'; delete from entitlement_definitions where key='feature_finance';
set search_path = public, extensions;

-- ---------- plan flag ----------
insert into entitlement_definitions (key, value_type, description) values ('feature_finance', 'boolean', 'Company finance: revenue, expenses, profit, payroll, export');
insert into plan_entitlements (plan_id, key, bool_value)
select p.id, 'feature_finance', true from plans p where p.code in ('professional', 'enterprise');

create or replace function app_private.has_feature(p_company uuid, p_key text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select pe.bool_value from app_private.live_subscription(p_company) ls
                   join public.plan_entitlements pe on pe.plan_id = ls.plan_id and pe.key = p_key), false)
$$;
revoke all on function app_private.has_feature(uuid, text) from public, anon, authenticated;

-- ---------- permissions and roles ----------
insert into permissions (key, module) values ('finance.read', 'finance'), ('finance.write', 'finance'), ('finance.close', 'finance'), ('finance.export', 'finance');
insert into roles (key, name, description) values ('accountant', 'Accountant', 'Finance only: revenue, expenses, profit, payroll and export');
insert into role_permissions (role_id, permission_id)
select r.id, p.id from roles r join permissions p on
  (r.key = 'owner' and p.key like 'finance.%')
  or (r.key = 'manager' and p.key in ('finance.read', 'finance.write', 'finance.export'))
  or (r.key = 'accountant' and p.key in ('finance.read', 'finance.write', 'finance.close', 'finance.export',
        'bookings.read', 'trips.read', 'routes.read', 'buses.read', 'drivers.read'));

create or replace function app_private.finance_can(p_company uuid, p_perm text) returns boolean
language sql stable security definer set search_path = '' as $$
  select app_private.has_permission(p_company, p_perm) and app_private.has_feature(p_company, 'feature_finance')
$$;
revoke all on function app_private.finance_can(uuid, text) from public, anon, authenticated;

-- which companies the caller may use finance in, and how (drives navigation and buttons)
create function public.my_finance_access() returns table (company_id uuid, can_read boolean, can_write boolean, can_close boolean, can_export boolean)
language sql stable security definer set search_path = '' as $$
  select c, app_private.finance_can(c, 'finance.read'), app_private.finance_can(c, 'finance.write'),
         app_private.finance_can(c, 'finance.close'), app_private.finance_can(c, 'finance.export')
  from app_private.current_company_ids() c
  where auth.uid() is not null and app_private.finance_can(c, 'finance.read')
$$;

-- ---------- revenue lines (one company, signed amounts) ----------
create function app_private.finance_revenue_lines(p_company uuid, p_from date, p_to date)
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
    select c.created_at, 'agent_commission', -c.commission_amount, c.currency, t.route_id, null::uuid, null::text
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

-- ---------- revenue summary (what the screen reads) ----------
create function public.finance_revenue(p_from date, p_to date)
returns table (company_id uuid, day date, source text, route_id uuid, route_name text, currency text, amount numeric, entries bigint)
language plpgsql stable security definer set search_path = '' as $$
declare v uuid[]; c uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  select coalesce(array_agg(x), '{}') into v from app_private.current_company_ids() x where app_private.finance_can(x, 'finance.read');
  if cardinality(v) = 0 then raise exception 'forbidden' using errcode = '42501'; end if;
  foreach c in array v loop
    return query
      select c, l.day, l.source, l.route_id, r.name::text, l.currency, sum(l.amount)::numeric, count(*)
      from app_private.finance_revenue_lines(c, p_from, p_to) l
      left join public.routes r on r.id = l.route_id and r.company_id = c
      group by l.day, l.source, l.route_id, r.name, l.currency;
  end loop;
end $$;

revoke all on function public.my_finance_access(), public.finance_revenue(date, date) from public, anon;
grant execute on function public.my_finance_access(), public.finance_revenue(date, date) to authenticated;
