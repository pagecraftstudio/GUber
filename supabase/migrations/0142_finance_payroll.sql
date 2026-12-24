-- 0142: company finance, Phase 4: driver pay profiles and monthly payroll (draft -> approved -> paid).
--
-- Decisions (user, 2026-12-24)
--  * Driver cash: NOT rebuilt. The shuttle already has driver collection and a manager-signed daily reconcile (0093). Payroll only READS the month's shuttle
--    differences per driver (declared - expected, negative = short) as an information column; deducting is a manual choice.
--  * Pay model per driver: monthly_salary and per_trip_rate (either may be 0), versioned by effective_from (append-only; the latest row on or before the month's last day applies).
--    net = salary + completed_trips x rate + bonus - advance - deduction, never negative (check).
--  * Run per company per calendar month (unique). draft: lines are editable and can be refreshed; approved: frozen; paid: frozen, one expense per driver (category driver_pay,
--    linked to the driver) is written in the same transaction, and payroll_payments records which expense paid which line. No double entry, Profit and export see it as an expense.
--  * Writes: finance.write (profiles, create, refresh, edit lines); finance.close (approve, pay). Read: finance.read. Plan feature required everywhere (finance_company).
--  * Immutability: profiles and payments append-only; runs move forward only and keep every other column; lines change only while their run is draft.
--  * Corrections after paid: void the expense (Phase 2) and add a bonus/deduction in the next run; a paid run is never reopened.
-- ROLLBACK: drop functions public.finance_set_driver_pay, finance_driver_pay, finance_payroll_create, finance_payroll_refresh, finance_payroll_set_line, finance_payroll_approve, finance_payroll_pay,
--   finance_payroll, app_private.payroll_fill, app_private.payroll_run_guard, app_private.payroll_line_guard; drop tables payroll_payments, payroll_lines, payroll_runs, driver_pay_profiles.
set search_path = public, extensions;

create table driver_pay_profiles (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  driver_id uuid not null,
  monthly_salary numeric(12,2) not null default 0 check (monthly_salary >= 0),
  per_trip_rate numeric(12,2) not null default 0 check (per_trip_rate >= 0),
  effective_from date not null,
  created_by uuid references profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (company_id, driver_id, effective_from),
  constraint pay_profile_driver_fk foreign key (company_id, driver_id) references drivers(company_id, id) on delete restrict
);

create table payroll_runs (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  period_month date not null check (period_month = date_trunc('month', period_month)::date),
  currency char(3) not null,
  status text not null default 'draft' check (status in ('draft', 'approved', 'paid')),
  created_by uuid references profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  approved_by uuid references profiles(id) on delete set null, approved_at timestamptz,
  paid_by uuid references profiles(id) on delete set null, paid_at timestamptz, paid_on date,
  unique (company_id, period_month),
  unique (company_id, id)
);

create table payroll_lines (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  run_id uuid not null,
  driver_id uuid not null,
  salary numeric(12,2) not null check (salary >= 0),
  trips_count integer not null check (trips_count >= 0),
  trip_rate numeric(12,2) not null check (trip_rate >= 0),
  bonus numeric(12,2) not null default 0 check (bonus >= 0),
  advance numeric(12,2) not null default 0 check (advance >= 0),
  deduction numeric(12,2) not null default 0 check (deduction >= 0),
  shuttle_difference numeric(12,2) not null default 0,
  note text check (note is null or length(note) <= 300),
  net numeric(12,2) generated always as (salary + trips_count * trip_rate + bonus - advance - deduction) stored,
  unique (run_id, driver_id),
  unique (company_id, id),
  constraint payroll_net_not_negative check (salary + trips_count * trip_rate + bonus - advance - deduction >= 0),
  constraint payroll_line_run_fk foreign key (company_id, run_id) references payroll_runs(company_id, id) on delete restrict,
  constraint payroll_line_driver_fk foreign key (company_id, driver_id) references drivers(company_id, id) on delete restrict
);

create table payroll_payments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  line_id uuid not null,
  expense_id uuid not null,
  created_at timestamptz not null default now(),
  unique (line_id),
  constraint payroll_pay_line_fk foreign key (company_id, line_id) references payroll_lines(company_id, id) on delete restrict,
  constraint payroll_pay_expense_fk foreign key (company_id, expense_id) references expenses(company_id, id) on delete restrict
);

create trigger pay_profiles_append_only before update or delete on driver_pay_profiles for each row execute function app_private.finance_append_only();
create trigger payroll_payments_append_only before update or delete on payroll_payments for each row execute function app_private.finance_append_only();

create function app_private.payroll_run_guard() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then raise exception 'payroll runs cannot be deleted' using errcode = '23514'; end if;
  if (new.id, new.company_id, new.period_month, new.currency, new.created_by, new.created_at) is distinct from (old.id, old.company_id, old.period_month, old.currency, old.created_by, old.created_at)
     or not ((old.status = 'draft' and new.status in ('draft', 'approved')) or (old.status = 'approved' and new.status in ('approved', 'paid')) or (old.status = 'paid' and new.status = 'paid'))
     or (old.status in ('approved', 'paid') and (new.approved_by, new.approved_at) is distinct from (old.approved_by, old.approved_at) and old.approved_at is not null)
     or (old.status = 'paid' and (new.paid_by, new.paid_at, new.paid_on) is distinct from (old.paid_by, old.paid_at, old.paid_on)) then
    raise exception 'invalid payroll run change' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function app_private.payroll_run_guard() from public, anon, authenticated;
create trigger payroll_runs_guard before update or delete on payroll_runs for each row execute function app_private.payroll_run_guard();

create function app_private.payroll_line_guard() returns trigger language plpgsql set search_path = '' as $$
declare v_status text; v_run uuid := case when tg_op = 'INSERT' then new.run_id else old.run_id end;
begin
  select status into v_status from public.payroll_runs where id = v_run;
  if v_status is distinct from 'draft' then raise exception 'payroll lines change only while the run is a draft' using errcode = '23514'; end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function app_private.payroll_line_guard() from public, anon, authenticated;
create trigger payroll_lines_guard before insert or update or delete on payroll_lines for each row execute function app_private.payroll_line_guard();

do $g$ declare t text; begin
  foreach t in array array['driver_pay_profiles', 'payroll_runs', 'payroll_lines', 'payroll_payments'] loop
    execute format('create trigger "000_tenant_guard" before insert or update on public.%I for each row execute function app_private.tenant_guard()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy finance_select on public.%I for select to authenticated using (app_private.finance_can(company_id, ''finance.read''))', t);
    execute format('create policy platform_select on public.%I for select to authenticated using (app_private.is_platform_user())', t);
  end loop;
end $g$;

-- ---------- pay profiles ----------
create function public.finance_set_driver_pay(p_driver uuid, p_salary numeric, p_rate numeric, p_from date) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); v_id uuid;
begin
  if p_salary is null or p_rate is null or p_from is null or p_salary < 0 or p_rate < 0 or p_salary <> round(p_salary, 2) or p_rate <> round(p_rate, 2)
     or p_salary >= 10000000000 or p_rate >= 10000000000 then raise exception 'invalid input' using errcode = '22023'; end if;
  if not exists (select 1 from public.drivers where id = p_driver and company_id = v_co) then raise exception 'driver not found' using errcode = 'P0002'; end if;
  insert into public.driver_pay_profiles (company_id, driver_id, monthly_salary, per_trip_rate, effective_from, created_by) values (v_co, p_driver, p_salary, p_rate, p_from, auth.uid()) returning id into v_id;
  perform app_private.write_audit('company_user', v_co, 'finance.pay_profile_set', 'driver', p_driver, jsonb_build_object('salary', p_salary, 'rate', p_rate, 'from', p_from));
  return jsonb_build_object('id', v_id);
exception when unique_violation then raise exception 'a pay rule already starts on that date' using errcode = '23505';
end $$;

create function public.finance_driver_pay()
returns table (driver_id uuid, driver_name text, driver_status text, monthly_salary numeric, per_trip_rate numeric, effective_from date)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.read');
begin
  return query
    select d.id, d.full_name::text, d.status::text, p.monthly_salary, p.per_trip_rate, p.effective_from
    from public.drivers d
    left join lateral (select x.* from public.driver_pay_profiles x where x.company_id = d.company_id and x.driver_id = d.id and x.effective_from <= current_date order by x.effective_from desc limit 1) p on true
    where d.company_id = v_co order by d.status, d.full_name;
end $$;

-- ---------- run lines: (re)computed from pay rules and trips; bonus / advance / deduction / note are kept ----------
create function app_private.payroll_fill(p_co uuid, p_run uuid, p_month date) returns void language plpgsql security definer set search_path = '' as $$
declare v_tz text := coalesce((select s.timezone from public.company_settings s where s.company_id = p_co), 'Africa/Cairo'); v_end date := (p_month + interval '1 month - 1 day')::date;
begin
  insert into public.payroll_lines (company_id, run_id, driver_id, salary, trips_count, trip_rate, shuttle_difference)
  select p_co, p_run, d.id, p.monthly_salary, tc.n, p.per_trip_rate, coalesce(sd.diff, 0)
  from public.drivers d
  join lateral (select x.* from public.driver_pay_profiles x where x.company_id = d.company_id and x.driver_id = d.id and x.effective_from <= v_end order by x.effective_from desc limit 1) p on true
  cross join lateral (select count(*)::int n from public.trips t where t.company_id = d.company_id and t.driver_id = d.id and t.status = 'completed'
                        and (t.departure_at at time zone v_tz)::date between p_month and v_end) tc
  cross join lateral (select sum(l.difference) diff from public.shuttle_reconciliation_lines l join public.shuttle_reconciliations r on r.id = l.reconciliation_id and r.company_id = l.company_id
                        where l.company_id = d.company_id and d.user_id is not null and l.collector_id = d.user_id and (r.reconciled_at at time zone v_tz)::date between p_month and v_end) sd
  where d.company_id = p_co
  on conflict (run_id, driver_id) do update set salary = excluded.salary, trips_count = excluded.trips_count, trip_rate = excluded.trip_rate, shuttle_difference = excluded.shuttle_difference;
end $$;
revoke all on function app_private.payroll_fill(uuid, uuid, date) from public, anon, authenticated;

create function public.finance_payroll_create(p_month date) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); v_m date := date_trunc('month', p_month)::date; v_id uuid; v_cur text; v_tz text; v_n int;
begin
  if p_month is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select coalesce(s.currency, 'EGP'), coalesce(s.timezone, 'Africa/Cairo') into v_cur, v_tz from (select 1) x left join public.company_settings s on s.company_id = v_co;
  if v_m > date_trunc('month', now() at time zone v_tz)::date then raise exception 'the month has not started' using errcode = '22023'; end if;
  insert into public.payroll_runs (company_id, period_month, currency, created_by) values (v_co, v_m, v_cur, auth.uid()) returning id into v_id;
  perform app_private.payroll_fill(v_co, v_id, v_m);
  select count(*) into v_n from public.payroll_lines where run_id = v_id;
  if v_n = 0 then raise exception 'no driver has a pay rule for that month' using errcode = 'P0002'; end if;
  perform app_private.write_audit('company_user', v_co, 'finance.payroll_created', 'payroll_run', v_id, jsonb_build_object('month', v_m, 'drivers', v_n));
  return jsonb_build_object('id', v_id);
exception when unique_violation then raise exception 'a payroll run already exists for that month' using errcode = '23505';
end $$;

create function public.finance_payroll_refresh(p_run uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); r public.payroll_runs%rowtype;
begin
  select * into r from public.payroll_runs where id = p_run and company_id = v_co for update;
  if not found then raise exception 'run not found' using errcode = 'P0002'; end if;
  if r.status <> 'draft' then raise exception 'only a draft can be refreshed' using errcode = '23514'; end if;
  perform app_private.payroll_fill(v_co, p_run, r.period_month);
  perform app_private.write_audit('company_user', v_co, 'finance.payroll_refreshed', 'payroll_run', p_run, jsonb_build_object('month', r.period_month));
  return jsonb_build_object('id', p_run);
end $$;

create function public.finance_payroll_set_line(p_line uuid, p_bonus numeric, p_advance numeric, p_deduction numeric, p_note text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); l public.payroll_lines%rowtype;
begin
  if p_bonus is null or p_advance is null or p_deduction is null or least(p_bonus, p_advance, p_deduction) < 0 or greatest(p_bonus, p_advance, p_deduction) >= 10000000000
     or p_bonus <> round(p_bonus, 2) or p_advance <> round(p_advance, 2) or p_deduction <> round(p_deduction, 2) then raise exception 'invalid input' using errcode = '22023'; end if;
  select * into l from public.payroll_lines where id = p_line and company_id = v_co for update;
  if not found then raise exception 'line not found' using errcode = 'P0002'; end if;
  update public.payroll_lines set bonus = p_bonus, advance = p_advance, deduction = p_deduction, note = nullif(trim(coalesce(p_note, '')), '') where id = p_line;  -- 23514 if the net would go negative or the run is not a draft
  perform app_private.write_audit('company_user', v_co, 'finance.payroll_line_set', 'payroll_run', l.run_id, jsonb_build_object('driver_id', l.driver_id, 'bonus', p_bonus, 'advance', p_advance, 'deduction', p_deduction));
  return jsonb_build_object('id', p_line);
end $$;

create function public.finance_payroll_approve(p_run uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.close'); r public.payroll_runs%rowtype;
begin
  select * into r from public.payroll_runs where id = p_run and company_id = v_co for update;
  if not found then raise exception 'run not found' using errcode = 'P0002'; end if;
  if r.status <> 'draft' then raise exception 'only a draft can be approved' using errcode = '23514'; end if;
  update public.payroll_runs set status = 'approved', approved_by = auth.uid(), approved_at = now() where id = p_run;
  perform app_private.write_audit('company_user', v_co, 'finance.payroll_approved', 'payroll_run', p_run, jsonb_build_object('month', r.period_month, 'total', (select sum(net) from public.payroll_lines where run_id = p_run)));
  return jsonb_build_object('id', p_run);
end $$;

create function public.finance_payroll_pay(p_run uuid, p_paid_on date) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.close'); r public.payroll_runs%rowtype; l record; v_cat uuid; v_exp uuid; v_tz text; v_n int := 0;
begin
  if p_paid_on is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select * into r from public.payroll_runs where id = p_run and company_id = v_co for update;
  if not found then raise exception 'run not found' using errcode = 'P0002'; end if;
  if r.status <> 'approved' then raise exception 'only an approved run can be paid' using errcode = '23514'; end if;
  select coalesce(timezone, 'Africa/Cairo') into v_tz from (select 1) x left join public.company_settings s on s.company_id = v_co;
  if p_paid_on > (now() at time zone v_tz)::date + 1 then raise exception 'date is in the future' using errcode = '22023'; end if;
  select id into v_cat from public.expense_categories where company_id = v_co and code = 'driver_pay';
  if v_cat is null then raise exception 'driver pay category missing' using errcode = 'P0002'; end if;
  for l in select pl.*, d.full_name from public.payroll_lines pl join public.drivers d on d.id = pl.driver_id and d.company_id = pl.company_id where pl.run_id = p_run and pl.net > 0 order by pl.id loop
    insert into public.expenses (company_id, category_id, amount, currency, spent_on, vendor, note, driver_id, created_by)
    values (v_co, v_cat, l.net, r.currency, p_paid_on, l.full_name, 'Payroll ' || to_char(r.period_month, 'YYYY-MM'), l.driver_id, auth.uid()) returning id into v_exp;
    insert into public.payroll_payments (company_id, line_id, expense_id) values (v_co, l.id, v_exp);
    v_n := v_n + 1;
  end loop;
  update public.payroll_runs set status = 'paid', paid_by = auth.uid(), paid_at = now(), paid_on = p_paid_on where id = p_run;
  perform app_private.write_audit('company_user', v_co, 'finance.payroll_paid', 'payroll_run', p_run, jsonb_build_object('month', r.period_month, 'drivers', v_n, 'paid_on', p_paid_on));
  return jsonb_build_object('id', p_run, 'expenses', v_n);
end $$;

-- ---------- read: one month ----------
create function public.finance_payroll(p_month date)
returns table (run_id uuid, status text, period_month date, currency text, paid_on date, line_id uuid, driver_id uuid, driver_name text, salary numeric, trips_count integer, trip_rate numeric,
               bonus numeric, advance numeric, deduction numeric, shuttle_difference numeric, note text, net numeric)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_co uuid := app_private.finance_company('finance.read');
begin
  if p_month is null then raise exception 'invalid input' using errcode = '22023'; end if;
  return query
    select r.id, r.status, r.period_month, r.currency::text, r.paid_on, l.id, l.driver_id, d.full_name::text, l.salary, l.trips_count, l.trip_rate, l.bonus, l.advance, l.deduction, l.shuttle_difference, l.note, l.net
    from public.payroll_runs r join public.payroll_lines l on l.run_id = r.id and l.company_id = r.company_id join public.drivers d on d.id = l.driver_id and d.company_id = l.company_id
    where r.company_id = v_co and r.period_month = date_trunc('month', p_month)::date order by d.full_name;
end $$;

revoke all on function public.finance_set_driver_pay(uuid, numeric, numeric, date), public.finance_driver_pay(), public.finance_payroll_create(date), public.finance_payroll_refresh(uuid),
  public.finance_payroll_set_line(uuid, numeric, numeric, numeric, text), public.finance_payroll_approve(uuid), public.finance_payroll_pay(uuid, date), public.finance_payroll(date) from public, anon;
grant execute on function public.finance_set_driver_pay(uuid, numeric, numeric, date), public.finance_driver_pay(), public.finance_payroll_create(date), public.finance_payroll_refresh(uuid),
  public.finance_payroll_set_line(uuid, numeric, numeric, numeric, text), public.finance_payroll_approve(uuid), public.finance_payroll_pay(uuid, date), public.finance_payroll(date) to authenticated;
