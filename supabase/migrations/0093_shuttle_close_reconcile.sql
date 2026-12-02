-- 0093: Continuous Shuttle S8b - close a day, reconcile its cash (DB only). Builds on 0075 (days), 0078 (sweep), 0088 (cash ledger), 0092 (notices).
-- No existing function or table is changed. New objects only.
--
-- RULES
--   * shuttle_close_day(day): permission shuttle.operate (owner, manager, operations). Never a driver, never a job (owner decision: manual only).
--       Refuses with outcome 'blocked' (and the counts + the live buses) while any session is not completed, any leg is in transit, or any booking is still 'boarded'.
--       Then it sweeps what is left on the day's runs with the existing app_private.shuttle_sweep_at_departure (requested -> expired, confirmed -> no_show, seats released),
--       so S8a tells the owners of expired requests, and sets the day 'closed' + closed_at. Closing twice answers 'already_closed' (natural idempotency, no key).
--   * shuttle_reconcile_day(day, declared, note): permission shuttle.config (owner, manager): signing off cash is a money decision, same level as a void.
--       declared = [{"collector_id": uuid|null, "method": "cash|vodafone_cash|instapay", "amount": >= 0}], one entry per (collector, method) the ledger shows, none extra.
--       Expected = the ledger NET per (collector, method) for the day, where a VOID counts for the collector of the payment it reverses (not for the manager who voided).
--       Any difference needs a note (3..300 chars). Writes one shuttle_reconciliations row + its lines and sets the day 'reconciled'. Needs the day 'closed'.
--       Outcomes (not errors): reconciled, already_reconciled, not_closed, declaration_mismatch (missing / unknown lists), note_required. Malformed input stays an error.
--   * A reconciled day LOCKS cash: a trigger on shuttle_payments refuses any collect or void for a booking of that day (23514). Money still owed then stays on the unpaid list.
--       DECISION OPEN: a late payer after reconcile has no path in V1.
--   * shuttle_day_ledger(day): read for staff with shuttle.read. Blockers always; cash part (totals, expected lines, stored reconciliation) only with shuttle.cash.
--   * Tables are append-only (forbid_modify), tenant guard, RLS: select for shuttle.cash and platform, no client writes. One reconciliation per day (unique day_id).
--
-- LOCKS: close = day FOR UPDATE -> sessions (id order) -> runs (id order) -> bookings (inside the sweep): the global order. Every other shuttle writer takes the day FOR SHARE first,
--   so a close waits for them and they wait for it. Reconcile = day FOR UPDATE, reads only. The payment guard takes the day FOR SHARE AFTER the booking lock (collect's order);
--   it can only meet a close on a boarded/completed booking, which the sweep never locks, so no cycle. A 40P01 would still be safe: one side aborts, nothing is half-done.
-- NOT HERE: the S6b shuttle_unpaid.by_collector counts a void for the voider, not the original collector (S8c screens use shuttle_day_ledger instead).
-- ROLLBACK (only while no reconciliation matters):
--   drop trigger shuttle_payment_day_guard on public.shuttle_payments;
--   drop function public.shuttle_day_ledger(uuid), public.shuttle_reconcile_day(uuid, jsonb, text), public.shuttle_close_day(uuid),
--     app_private.shuttle_reconciliation_view(uuid), app_private.shuttle_day_totals(uuid), app_private.shuttle_day_blockers(uuid),
--     app_private.shuttle_cash_expected(uuid), app_private.shuttle_payment_day_guard();
--   drop table public.shuttle_reconciliation_lines, public.shuttle_reconciliations;   -- a closed/reconciled day stays so; reopen is not supported
-- RUNNER NOTE: apply before deploying S8c code.
set search_path = public, extensions;

-- ======================= TABLES (append-only) =======================
create table public.shuttle_reconciliations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  day_id uuid not null,
  reconciled_by uuid references public.profiles(id) on delete set null,
  reconciled_at timestamptz not null default now(),
  due_total numeric(12,2) not null check (due_total >= 0),
  collected_total numeric(12,2) not null,
  outstanding_total numeric(12,2) not null check (outstanding_total >= 0),
  pass_bookings integer not null check (pass_bookings >= 0),
  unpaid_bookings integer not null check (unpaid_bookings >= 0),
  note text check (note is null or length(note) between 3 and 300),
  unique (company_id, id),
  constraint shuttle_recon_day_uq unique (day_id),
  constraint shuttle_recon_day_fk foreign key (company_id, day_id) references public.shuttle_operating_days(company_id, id) on delete restrict
);

create table public.shuttle_reconciliation_lines (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  reconciliation_id uuid not null,
  collector_id uuid,                      -- no FK: the line is a record; a deleted profile must not touch it
  collector_name text,
  collector_role text,
  method text not null check (method in ('cash', 'vodafone_cash', 'instapay')),
  expected numeric(12,2) not null check (expected >= 0),
  declared numeric(12,2) not null check (declared >= 0),
  difference numeric(12,2) generated always as (declared - expected) stored,
  unique (company_id, id),
  constraint shuttle_recon_lines_fk foreign key (company_id, reconciliation_id) references public.shuttle_reconciliations(company_id, id) on delete restrict
);
create unique index shuttle_recon_lines_uq on public.shuttle_reconciliation_lines (reconciliation_id, coalesce(collector_id, '00000000-0000-0000-0000-000000000000'::uuid), method);

do $$ declare t text; begin
  foreach t in array array['shuttle_reconciliations', 'shuttle_reconciliation_lines'] loop
    execute format('create trigger "000_tenant_guard" before insert or update on public.%I for each row execute function app_private.tenant_guard()', t);
    execute format('create trigger forbid_modify_row before update or delete on public.%I for each row execute function app_private.forbid_modify()', t);
    execute format('create trigger forbid_modify_stmt before truncate on public.%I for each statement execute function app_private.forbid_modify()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy tenant_select on public.%I for select to authenticated using (app_private.has_permission(company_id, ''shuttle.cash''))', t);
    execute format('create policy platform_select on public.%I for select to authenticated using (app_private.is_platform_user())', t);
  end loop;
end $$;

-- ======================= CASH LOCK AFTER RECONCILE =======================
create function app_private.shuttle_payment_day_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_status text;
begin
  select d.status into v_status from public.shuttle_bookings b join public.shuttle_operating_days d on d.company_id = b.company_id and d.id = b.day_id
   where b.company_id = new.company_id and b.id = new.booking_id for share of d;       -- serialises with shuttle_reconcile_day
  if v_status = 'reconciled' then raise exception 'shuttle day is reconciled: cash is locked' using errcode = '23514'; end if;
  return new;
end $$;
revoke all on function app_private.shuttle_payment_day_guard() from public, anon, authenticated;
create trigger shuttle_payment_day_guard before insert on public.shuttle_payments for each row execute function app_private.shuttle_payment_day_guard();

-- ======================= HELPERS (read only) =======================
-- ledger NET per (collector, method) for the day; a void belongs to the collector of the payment it reverses
create function app_private.shuttle_cash_expected(p_day uuid) returns table (collector_id uuid, collector_name text, collector_role text, method text, expected numeric)
language sql stable security definer set search_path = '' as $$
  select o.collected_by, max(pr.full_name), max(o.collected_role), p.method, sum(case p.kind when 'collect' then p.amount else -p.amount end)
    from public.shuttle_payments p
    join public.shuttle_bookings b on b.company_id = p.company_id and b.id = p.booking_id
    join public.shuttle_payments o on o.company_id = p.company_id and o.id = coalesce(p.voids_payment_id, p.id)
    left join public.profiles pr on pr.id = o.collected_by
   where b.day_id = p_day
   group by o.collected_by, p.method
  having sum(case p.kind when 'collect' then p.amount else -p.amount end) <> 0
$$;
revoke all on function app_private.shuttle_cash_expected(uuid) from public, anon, authenticated;

create function app_private.shuttle_day_blockers(p_day uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'sessions_live', (select count(*) from public.shuttle_vehicle_sessions s where s.day_id = p_day and s.state <> 'completed'),
    'legs_in_transit', (select count(*) from public.shuttle_legs l join public.shuttle_runs r on r.id = l.run_id where r.day_id = p_day and l.status = 'in_transit'),
    'aboard', (select count(*) from public.shuttle_bookings b where b.day_id = p_day and b.status = 'boarded'),
    'live_sessions', coalesce((select jsonb_agg(jsonb_build_object('session_id', x.id, 'plate', x.plate, 'state', x.state) order by x.id)
                                 from (select s.id, bu.plate_number as plate, s.state from public.shuttle_vehicle_sessions s join public.buses bu on bu.id = s.vehicle_id
                                        where s.day_id = p_day and s.state <> 'completed' order by s.id limit 50) x), '[]'::jsonb))
$$;
revoke all on function app_private.shuttle_day_blockers(uuid) from public, anon, authenticated;

-- collected = the whole ledger of the day (also money on a booking whose boarding was voided later); outstanding = what alighted cash passengers still owe
create function app_private.shuttle_day_totals(p_day uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'due', coalesce((select sum(b.fare_due) from public.shuttle_bookings b where b.day_id = p_day and b.status in ('boarded', 'completed')), 0),
    'collected', coalesce((select sum(case p.kind when 'collect' then p.amount else -p.amount end) from public.shuttle_payments p
                             join public.shuttle_bookings b on b.company_id = p.company_id and b.id = p.booking_id where b.day_id = p_day), 0),
    'outstanding', coalesce((select sum(bl.balance) from public.shuttle_bookings b cross join lateral app_private.shuttle_balance(b.id) bl
                              where b.day_id = p_day and b.status = 'completed' and b.payment_mode = 'cash' and bl.balance > 0), 0),
    'pass_bookings', (select count(*) from public.shuttle_bookings b where b.day_id = p_day and b.status in ('boarded', 'completed') and b.payment_mode = 'subscription'),
    'unpaid_bookings', (select count(*) from public.shuttle_bookings b cross join lateral app_private.shuttle_balance(b.id) bl
                         where b.day_id = p_day and b.status = 'completed' and b.payment_mode = 'cash' and bl.balance > 0))
$$;
revoke all on function app_private.shuttle_day_totals(uuid) from public, anon, authenticated;

create function app_private.shuttle_reconciliation_view(p_rec uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('reconciliation_id', r.id, 'day_id', r.day_id, 'reconciled_at', r.reconciled_at, 'reconciled_by', r.reconciled_by,
           'reconciled_by_name', (select pr.full_name from public.profiles pr where pr.id = r.reconciled_by), 'note', r.note,
           'totals', jsonb_build_object('due', r.due_total, 'collected', r.collected_total, 'outstanding', r.outstanding_total, 'pass_bookings', r.pass_bookings, 'unpaid_bookings', r.unpaid_bookings),
           'lines', coalesce((select jsonb_agg(jsonb_build_object('collector_id', l.collector_id, 'name', l.collector_name, 'role', l.collector_role, 'method', l.method,
                      'expected', l.expected, 'declared', l.declared, 'difference', l.difference) order by l.collector_name nulls last, l.method, l.id)
                    from public.shuttle_reconciliation_lines l where l.reconciliation_id = r.id), '[]'::jsonb))
    from public.shuttle_reconciliations r where r.id = p_rec
$$;
revoke all on function app_private.shuttle_reconciliation_view(uuid) from public, anon, authenticated;

-- ======================= CLOSE =======================
create function public.shuttle_close_day(p_day_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_company uuid; d public.shuttle_operating_days%rowtype; v_block jsonb; r record; v_sw jsonb; v_exp integer := 0; v_ns integer := 0;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if p_day_id is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id into v_company from public.shuttle_operating_days x where x.id = p_day_id;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.operate') then raise exception 'day not found' using errcode = 'P0002'; end if;   -- authorize BEFORE the lock
  perform app_private.rate_limit_hit('shuttle.depart');
  select * into d from public.shuttle_operating_days x where x.id = p_day_id for update;
  if d.status in ('closed', 'reconciled') then
    return jsonb_build_object('outcome', 'already_closed', 'status', d.status, 'closed_at', d.closed_at, 'replayed', true); end if;
  if d.status <> 'open' then return jsonb_build_object('outcome', 'not_open', 'status', d.status, 'replayed', false); end if;

  perform 1 from public.shuttle_vehicle_sessions s where s.day_id = p_day_id order by s.id for update;
  v_block := app_private.shuttle_day_blockers(p_day_id);
  if (v_block ->> 'sessions_live')::int > 0 or (v_block ->> 'legs_in_transit')::int > 0 or (v_block ->> 'aboard')::int > 0 then
    return jsonb_build_object('outcome', 'blocked', 'blockers', v_block, 'replayed', false); end if;

  -- nobody is aboard and every bus is done: what is still requested or confirmed can never board
  for r in select x.id, x.session_id from public.shuttle_runs x where x.day_id = p_day_id order by x.id for update loop
    v_sw := app_private.shuttle_sweep_at_departure(r.id, v_company, p_day_id, r.session_id, 2147483647);
    v_exp := v_exp + (v_sw ->> 'expired')::int; v_ns := v_ns + (v_sw ->> 'no_show')::int;
  end loop;

  update public.shuttle_operating_days set status = 'closed', closed_at = now() where id = p_day_id;
  perform app_private.shuttle_log(v_company, p_day_id, null, 'day.closed', jsonb_build_object('expired', v_exp, 'no_show', v_ns));
  perform app_private.write_audit('company_user', v_company, 'shuttle_day.closed', 'shuttle_day', p_day_id, jsonb_build_object('expired', v_exp, 'no_show', v_ns));
  return jsonb_build_object('outcome', 'closed', 'status', 'closed', 'swept_expired', v_exp, 'swept_no_show', v_ns, 'replayed', false);
end $$;

-- ======================= RECONCILE =======================
create function public.shuttle_reconcile_day(p_day_id uuid, p_declared jsonb, p_note text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_company uuid; d public.shuttle_operating_days%rowtype; v_note text := nullif(btrim(coalesce(p_note, '')), ''); v_missing jsonb; v_unknown jsonb;
  v_totals jsonb; v_rec uuid; v_diff boolean; v_old uuid; v_zero constant uuid := '00000000-0000-0000-0000-000000000000';
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if p_day_id is null or p_declared is null or jsonb_typeof(p_declared) <> 'array' or jsonb_array_length(p_declared) > 500
     or (v_note is not null and (length(v_note) not between 3 and 300 or v_note ~ '[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]')) then
    raise exception 'invalid input' using errcode = '22023'; end if;
  if exists (select 1 from jsonb_array_elements(p_declared) e
              where jsonb_typeof(e) <> 'object' or coalesce(jsonb_typeof(e -> 'amount'), '') <> 'number'
                 or coalesce(e ->> 'method', '') not in ('cash', 'vodafone_cash', 'instapay')
                 or (e ->> 'amount')::numeric < 0 or (e ->> 'amount')::numeric > 10000000 or scale((e ->> 'amount')::numeric) > 2
                 or coalesce(jsonb_typeof(e -> 'collector_id'), 'null') not in ('string', 'null')
                 or (jsonb_typeof(e -> 'collector_id') = 'string' and (e ->> 'collector_id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')) then
    raise exception 'invalid input' using errcode = '22023'; end if;
  if (select count(*) from jsonb_array_elements(p_declared)) <>
     (select count(distinct (coalesce((e ->> 'collector_id')::uuid, v_zero), e ->> 'method')) from jsonb_array_elements(p_declared) e) then
    raise exception 'duplicate declaration' using errcode = '22023'; end if;

  select x.company_id into v_company from public.shuttle_operating_days x where x.id = p_day_id;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'day not found' using errcode = 'P0002'; end if;   -- authorize BEFORE the lock
  perform app_private.rate_limit_hit('shuttle.collect');
  select * into d from public.shuttle_operating_days x where x.id = p_day_id for update;   -- also holds off every payment insert (shuttle_payment_day_guard)

  if d.status = 'reconciled' then
    select r.id into v_old from public.shuttle_reconciliations r where r.day_id = p_day_id;
    return jsonb_build_object('outcome', 'already_reconciled', 'replayed', true) || app_private.shuttle_reconciliation_view(v_old); end if;
  if d.status <> 'closed' then return jsonb_build_object('outcome', 'not_closed', 'status', d.status, 'replayed', false); end if;

  with decl as (select coalesce((e ->> 'collector_id')::uuid, v_zero) as k, (e ->> 'collector_id')::uuid as cid, e ->> 'method' as m, (e ->> 'amount')::numeric as amt from jsonb_array_elements(p_declared) e),
       exp as (select coalesce(x.collector_id, v_zero) as k, x.* from app_private.shuttle_cash_expected(p_day_id) x),
       j as (select coalesce(exp.k, decl.k) as k, coalesce(exp.method, decl.m) as m, exp.collector_id as ecid, exp.collector_name as ename, exp.expected, decl.amt, exp.method is null as no_exp, decl.m is null as no_decl
               from exp full join decl on exp.k = decl.k and exp.method = decl.m)
  select (select jsonb_agg(jsonb_build_object('collector_id', ecid, 'name', ename, 'method', m, 'expected', expected) order by ename nulls last, m) from j where no_decl),
         (select jsonb_agg(jsonb_build_object('collector_id', nullif(k, v_zero), 'method', m, 'declared', amt) order by k, m) from j where no_exp)
    into v_missing, v_unknown;
  if v_missing is not null or v_unknown is not null then
    return jsonb_build_object('outcome', 'declaration_mismatch', 'missing', coalesce(v_missing, '[]'::jsonb), 'unknown', coalesce(v_unknown, '[]'::jsonb), 'replayed', false); end if;

  select exists (select 1 from app_private.shuttle_cash_expected(p_day_id) x
                  join jsonb_array_elements(p_declared) e on coalesce((e ->> 'collector_id')::uuid, v_zero) = coalesce(x.collector_id, v_zero) and e ->> 'method' = x.method
                 where (e ->> 'amount')::numeric <> x.expected) into v_diff;
  if v_diff and v_note is null then return jsonb_build_object('outcome', 'note_required', 'replayed', false); end if;

  v_totals := app_private.shuttle_day_totals(p_day_id);
  insert into public.shuttle_reconciliations (company_id, day_id, reconciled_by, due_total, collected_total, outstanding_total, pass_bookings, unpaid_bookings, note)
  values (v_company, p_day_id, auth.uid(), (v_totals ->> 'due')::numeric, (v_totals ->> 'collected')::numeric, (v_totals ->> 'outstanding')::numeric,
          (v_totals ->> 'pass_bookings')::int, (v_totals ->> 'unpaid_bookings')::int, v_note) returning id into v_rec;
  insert into public.shuttle_reconciliation_lines (company_id, reconciliation_id, collector_id, collector_name, collector_role, method, expected, declared)
  select v_company, v_rec, x.collector_id, x.collector_name, x.collector_role, x.method, x.expected, (e ->> 'amount')::numeric
    from app_private.shuttle_cash_expected(p_day_id) x
    join jsonb_array_elements(p_declared) e on coalesce((e ->> 'collector_id')::uuid, v_zero) = coalesce(x.collector_id, v_zero) and e ->> 'method' = x.method;

  update public.shuttle_operating_days set status = 'reconciled' where id = p_day_id;
  perform app_private.shuttle_log(v_company, p_day_id, null, 'day.reconciled', jsonb_build_object('reconciliation_id', v_rec, 'with_difference', v_diff));
  perform app_private.write_audit('company_user', v_company, 'shuttle_day.reconciled', 'shuttle_day', p_day_id,
    jsonb_build_object('reconciliation_id', v_rec, 'with_difference', v_diff, 'collected', v_totals -> 'collected', 'outstanding', v_totals -> 'outstanding'));
  return jsonb_build_object('outcome', 'reconciled', 'replayed', false) || app_private.shuttle_reconciliation_view(v_rec);
end $$;

-- ======================= READ (screen) =======================
create function public.shuttle_day_ledger(p_day_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare d public.shuttle_operating_days%rowtype; v_cash boolean; v_rec uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into d from public.shuttle_operating_days x where x.id = p_day_id;
  if not found or not app_private.has_permission(d.company_id, 'shuttle.read') then raise exception 'day not found' using errcode = 'P0002'; end if;
  v_cash := app_private.has_permission(d.company_id, 'shuttle.cash');
  select r.id into v_rec from public.shuttle_reconciliations r where r.day_id = d.id;
  return jsonb_build_object('day', jsonb_build_object('id', d.id, 'status', d.status, 'service_date', d.service_date, 'closed_at', d.closed_at),
    'blockers', case when d.status = 'open' then app_private.shuttle_day_blockers(d.id) end,
    'cash', case when v_cash then jsonb_build_object('totals', app_private.shuttle_day_totals(d.id),
        'expected', coalesce((select jsonb_agg(jsonb_build_object('collector_id', x.collector_id, 'name', x.collector_name, 'role', x.collector_role, 'method', x.method, 'expected', x.expected)
                                               order by x.collector_name nulls last, x.method) from app_private.shuttle_cash_expected(d.id) x), '[]'::jsonb),
        'reconciliation', case when v_rec is not null then app_private.shuttle_reconciliation_view(v_rec) end) end);
end $$;

revoke all on function public.shuttle_close_day(uuid), public.shuttle_reconcile_day(uuid, jsonb, text), public.shuttle_day_ledger(uuid) from public, anon;
grant execute on function public.shuttle_close_day(uuid), public.shuttle_reconcile_day(uuid, jsonb, text), public.shuttle_day_ledger(uuid) to authenticated;
