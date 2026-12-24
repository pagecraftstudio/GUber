-- 0143: company finance, Phase 5: month close and export.
--
-- Rules
--  * finance_closes: append-only log (close / reopen), newest row (identity seq) is the state: closed_through = the last closed day (always a month end, never the current month).
--    close: finance.close, closes through the end of p_month (must be a finished month after the current closed_through). reopen: finance.close, a reason, steps back to the previous closed
--    month (or none). Both lock the company row, audited. There is no way to edit or delete a log row.
--  * What a closed period freezes (entries dated on or before closed_through):
--      - a NEW expense (and so a payroll payment) cannot be dated in a closed period (trigger, 23514). Expenses are already append-only, so closed history cannot change.
--      - a void of an expense that sits in a closed period is written dated closed_through + 1 (the first open day), so the closed month's numbers never move. finance_expenses marks a row
--        voided only when its reversal falls on or before the end of the range asked for, so every report stays equal to the signed ledger (profit uses ledger dates).
--      - a payroll run cannot be created for a closed month.
--    Revenue is not blocked (customers keep paying): it is cash-basis and every ledger row is stamped when it happens, so a closed month's revenue does not drift except for sources whose own
--    flow lets staff pick the date (agent collections, shuttle collections, subscription paid_at).
--  * Export RPCs need finance.export and return stable signed ledger rows (reversals negative, account_code from the category) for revenue, expenses and payroll.
-- ROLLBACK: drop functions public.finance_close_month, finance_reopen, finance_close_state, finance_export_revenue, finance_export_expenses, finance_export_payroll, app_private.finance_closed_through,
--   app_private.expenses_period_guard; drop trigger expenses_period_guard on expenses; drop table finance_closes; restore finance_void_expense / finance_expenses from 0140 and finance_payroll_create from 0142.
set search_path = public, extensions;

create table finance_closes (
  seq bigint generated always as identity primary key,
  id uuid not null default gen_random_uuid() unique,
  company_id uuid not null references companies(id) on delete restrict,
  kind text not null check (kind in ('close', 'reopen')),
  closed_through date check (closed_through is null or closed_through = (date_trunc('month', closed_through) + interval '1 month - 1 day')::date),
  reason text check (reason is null or length(reason) between 3 and 300),
  created_by uuid references profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint closes_shape check ((kind = 'close' and closed_through is not null) or (kind = 'reopen' and reason is not null))
);
create index finance_closes_company_idx on finance_closes (company_id, seq desc);
create trigger finance_closes_append_only before update or delete on finance_closes for each row execute function app_private.finance_append_only();
create trigger "000_tenant_guard" before insert or update on finance_closes for each row execute function app_private.tenant_guard();
alter table finance_closes enable row level security;
grant select on finance_closes to authenticated;
create policy finance_select on finance_closes for select to authenticated using (app_private.finance_can(company_id, 'finance.read'));
create policy platform_select on finance_closes for select to authenticated using (app_private.is_platform_user());

create function app_private.finance_closed_through(p_company uuid) returns date language sql stable security definer set search_path = '' as $$
  select (select c.closed_through from public.finance_closes c where c.company_id = p_company order by c.seq desc limit 1)
$$;
revoke all on function app_private.finance_closed_through(uuid) from public, anon, authenticated;

create function app_private.expenses_period_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare v date;
begin
  perform 1 from public.companies where id = new.company_id for share;   -- waits for a close in progress, and a close waits for us
  v := app_private.finance_closed_through(new.company_id);
  if v is not null and new.spent_on <= v then raise exception 'that period is closed' using errcode = '23514'; end if;
  return new;
end $$;
revoke all on function app_private.expenses_period_guard() from public, anon, authenticated;
create trigger expenses_period_guard before insert on expenses for each row execute function app_private.expenses_period_guard();

create function public.finance_close_month(p_month date) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.close'); v_end date; v_cur date; v_tz text; v_id uuid;
begin
  if p_month is null then raise exception 'invalid input' using errcode = '22023'; end if;
  perform 1 from public.companies where id = v_co for update;
  select coalesce(s.timezone, 'Africa/Cairo') into v_tz from (select 1) x left join public.company_settings s on s.company_id = v_co;
  v_end := (date_trunc('month', p_month) + interval '1 month - 1 day')::date;
  if v_end >= date_trunc('month', now() at time zone v_tz)::date then raise exception 'the month has not finished' using errcode = '22023'; end if;
  v_cur := app_private.finance_closed_through(v_co);
  if v_cur is not null and v_end <= v_cur then raise exception 'that month is already closed' using errcode = '23514'; end if;
  insert into public.finance_closes (company_id, kind, closed_through, created_by) values (v_co, 'close', v_end, auth.uid()) returning id into v_id;
  perform app_private.write_audit('company_user', v_co, 'finance.period_closed', 'finance_period', v_id, jsonb_build_object('closed_through', v_end));
  return jsonb_build_object('id', v_id, 'closed_through', v_end);
end $$;

create function public.finance_reopen(p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.close'); v_cur date; v_prev date; v_id uuid; v_reason text := trim(coalesce(p_reason, ''));
begin
  if length(v_reason) not between 3 and 300 then raise exception 'a reason is required' using errcode = '22023'; end if;
  perform 1 from public.companies where id = v_co for update;
  v_cur := app_private.finance_closed_through(v_co);
  if v_cur is null then raise exception 'nothing is closed' using errcode = '23514'; end if;
  select max(c.closed_through) into v_prev from public.finance_closes c where c.company_id = v_co and c.kind = 'close' and c.closed_through < v_cur;
  insert into public.finance_closes (company_id, kind, closed_through, reason, created_by) values (v_co, 'reopen', v_prev, v_reason, auth.uid()) returning id into v_id;
  perform app_private.write_audit('company_user', v_co, 'finance.period_reopened', 'finance_period', v_id, jsonb_build_object('was', v_cur, 'now', v_prev, 'reason', v_reason));
  return jsonb_build_object('id', v_id, 'closed_through', v_prev);
end $$;

create function public.finance_close_state()
returns table (kind text, closed_through date, reason text, created_at timestamptz, is_current boolean)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.read');
begin
  return query select c.kind, c.closed_through, c.reason, c.created_at, c.seq = (select max(x.seq) from public.finance_closes x where x.company_id = v_co)
               from public.finance_closes c where c.company_id = v_co order by c.seq desc limit 24;
end $$;

-- ---------- changed functions (same signatures as before) ----------
create or replace function public.finance_void_expense(p_expense uuid, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); e public.expenses%rowtype; v_closed date := app_private.finance_closed_through(v_co); v_id uuid; v_reason text := trim(coalesce(p_reason, ''));
begin
  if length(v_reason) not between 3 and 300 then raise exception 'a reason is required' using errcode = '22023'; end if;
  select * into e from public.expenses where id = p_expense and company_id = v_co and kind = 'expense' for update;
  if not found then raise exception 'expense not found' using errcode = 'P0002'; end if;
  if exists (select 1 from public.expenses r where r.reverses_id = e.id) then raise exception 'already voided' using errcode = '23514'; end if;
  insert into public.expenses (company_id, kind, reverses_id, category_id, amount, currency, spent_on, reason, bus_id, trip_id, route_id, driver_id, created_by)
  values (v_co, 'reversal', e.id, e.category_id, e.amount, e.currency, case when v_closed is not null and e.spent_on <= v_closed then v_closed + 1 else e.spent_on end, v_reason, e.bus_id, e.trip_id, e.route_id, e.driver_id, auth.uid()) returning id into v_id;
  perform app_private.write_audit('company_user', v_co, 'finance.expense_voided', 'expense', e.id, jsonb_build_object('amount', e.amount, 'reason', v_reason));
  return jsonb_build_object('id', v_id);
end $$;

create or replace function public.finance_expenses(p_from date, p_to date)
returns table (id uuid, spent_on date, category_id uuid, category_name text, amount numeric, currency text, vendor text, note text, bus_id uuid, bus_label text, trip_id uuid, route_id uuid, route_name text, driver_id uuid,
               voided boolean, void_reason text, receipts jsonb, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.read');
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  return query
    select e.id, e.spent_on, e.category_id, c.name::text, e.amount, e.currency::text, e.vendor, e.note, e.bus_id, b.plate_number::text, e.trip_id, e.route_id, r.name::text, e.driver_id,
           (v.id is not null and v.spent_on <= p_to), case when v.spent_on <= p_to then v.reason end,
           coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'path', x.storage_path, 'mime', x.mime_type) order by x.created_at) from public.expense_receipts x where x.expense_id = e.id), '[]'::jsonb),
           e.created_at
    from public.expenses e
    join public.expense_categories c on c.id = e.category_id
    left join public.expenses v on v.reverses_id = e.id
    left join public.buses b on b.id = e.bus_id
    left join public.routes r on r.id = e.route_id
    where e.company_id = v_co and e.kind = 'expense' and e.spent_on between p_from and p_to
    order by e.spent_on desc, e.created_at desc;
end $$;

create or replace function public.finance_payroll_create(p_month date) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); v_m date := date_trunc('month', p_month)::date; v_id uuid; v_cur text; v_tz text; v_n int;
begin
  if p_month is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select coalesce(s.currency, 'EGP'), coalesce(s.timezone, 'Africa/Cairo') into v_cur, v_tz from (select 1) x left join public.company_settings s on s.company_id = v_co;
  if v_m + interval '1 month - 1 day' <= coalesce(app_private.finance_closed_through(v_co), date '0001-01-01') then raise exception 'that month is closed' using errcode = '23514'; end if;
  if v_m > date_trunc('month', now() at time zone v_tz)::date then raise exception 'the month has not started' using errcode = '22023'; end if;
  insert into public.payroll_runs (company_id, period_month, currency, created_by) values (v_co, v_m, v_cur, auth.uid()) returning id into v_id;
  perform app_private.payroll_fill(v_co, v_id, v_m);
  select count(*) into v_n from public.payroll_lines where run_id = v_id;
  if v_n = 0 then raise exception 'no driver has a pay rule for that month' using errcode = 'P0002'; end if;
  perform app_private.write_audit('company_user', v_co, 'finance.payroll_created', 'payroll_run', v_id, jsonb_build_object('month', v_m, 'drivers', v_n));
  return jsonb_build_object('id', v_id);
exception when unique_violation then raise exception 'a payroll run already exists for that month' using errcode = '23505';
end $$;

-- ---------- export (finance.export): stable signed ledger rows ----------
create function public.finance_export_revenue(p_from date, p_to date)
returns table (day date, source text, amount numeric, currency text, route_name text, reference text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.export');
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  return query select l.day, l.source, l.amount, l.currency, r.name::text, l.ref
    from app_private.finance_revenue_lines(v_co, p_from, p_to) l left join public.routes r on r.id = l.route_id and r.company_id = v_co order by l.day, l.occurred_at;
end $$;

create function public.finance_export_expenses(p_from date, p_to date)
returns table (spent_on date, kind text, category text, account_code text, amount numeric, currency text, vendor text, note text, bus text, route text, driver text, reason text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.export');
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  return query select e.spent_on, e.kind, c.name::text, c.account_code::text, case when e.kind = 'reversal' then -e.amount else e.amount end, e.currency::text, e.vendor, e.note,
                      b.plate_number::text, r.name::text, d.full_name::text, e.reason
    from public.expenses e join public.expense_categories c on c.id = e.category_id and c.company_id = e.company_id
    left join public.buses b on b.id = e.bus_id and b.company_id = e.company_id left join public.routes r on r.id = e.route_id and r.company_id = e.company_id
    left join public.drivers d on d.id = e.driver_id and d.company_id = e.company_id
    where e.company_id = v_co and e.spent_on between p_from and p_to order by e.spent_on, e.created_at;
end $$;

create function public.finance_export_payroll(p_from date, p_to date)
returns table (period_month date, status text, paid_on date, driver text, salary numeric, trips integer, trip_rate numeric, bonus numeric, advance numeric, deduction numeric, net numeric, currency text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.export');
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  return query select r.period_month, r.status, r.paid_on, d.full_name::text, l.salary, l.trips_count, l.trip_rate, l.bonus, l.advance, l.deduction, l.net, r.currency::text
    from public.payroll_runs r join public.payroll_lines l on l.run_id = r.id and l.company_id = r.company_id join public.drivers d on d.id = l.driver_id and d.company_id = l.company_id
    where r.company_id = v_co and r.period_month between date_trunc('month', p_from)::date and p_to order by r.period_month, d.full_name;
end $$;

revoke all on function public.finance_close_month(date), public.finance_reopen(text), public.finance_close_state(), public.finance_export_revenue(date, date),
  public.finance_export_expenses(date, date), public.finance_export_payroll(date, date) from public, anon;
grant execute on function public.finance_close_month(date), public.finance_reopen(text), public.finance_close_state(), public.finance_export_revenue(date, date),
  public.finance_export_expenses(date, date), public.finance_export_payroll(date, date) to authenticated;
