-- 0088: Continuous Shuttle S6b - fare due, the cash ledger, collect / void, the unpaid list. Builds on 0074-0087. No existing function is replaced.
--
-- RULES (plan section 12, decisions S-D4 fare matrix, S-D5 cash fallback, S-D7 due at alight, owner: the driver collects)
--   * shuttle_bookings.fare_due: fixed ONCE, when a booking becomes confirmed (decide, walk-in, MASAR boarding: one trigger covers all of them). = fare(from stop -> to stop) x seats, read
--     from shuttle_fares by the day's stop ids. 0 for a pass booking (payment_mode 'subscription': a pass is never charged). A trip with no fare row gets 0 (DECISION OPEN: refuse instead).
--     The trigger refuses any later change of fare_due.
--   * shuttle_payments: append-only ledger, never a mutable "paid" flag. Every row has its collector, role and time. A mistake is VOIDED by a reversal row with a reason, never edited.
--     balance = fare_due - collects + voids. A payment can be voided once. One idempotency key per (booking, key): a repeated key returns the original answer.
--   * shuttle_collect_payment(booking, amount, method, key, override): cash is collected once the passenger is aboard or has alighted (boarded | completed). Who: staff with shuttle.cash, OR the
--     DRIVER of the booking's run (shuttle.drive + is_my_shuttle_driver, i.e. while the session is live). Over-collection is refused unless a manager (shuttle.config) passes override = true.
--     Methods: cash always; vodafone_cash / instapay only when the company has that account in its payment settings (0054). A pass booking is refused (pass_booking).
--   * shuttle_void_payment: owner / manager (shuttle.config) only, a reason is required, audited.
--   * S-D5 (no ride left on the pass): the driver adds a normal WALK-IN (0079) and collects the fare. No new boarding path, the booking is a cash booking and shows in the unpaid list until paid.
--   * Answers are OUTCOMES, not errors: collected, already_paid, over_collection, pass_booking, not_boarded, method_unavailable, voided, already_voided. Malformed calls and "not yours" stay errors.
--   * Lock: the booking row FOR UPDATE (a subset of the global order day -> session -> run -> booking). Authorization comes BEFORE the lock.
-- NOT HERE: handing the day's cash to the office (reconciliation per driver) - shuttle_unpaid already returns collected per collector to compare against; screens and TS (S6c).
-- ROLLBACK (only while no payment exists): drop functions public.shuttle_driver_cash(uuid), public.shuttle_unpaid(uuid, date), public.shuttle_void_payment(uuid, text, text),
--   public.shuttle_collect_payment(uuid, numeric, text, text, boolean), app_private.shuttle_balance(uuid), app_private.shuttle_set_fare_due(); drop trigger shuttle_fare_due on shuttle_bookings;
--   drop table public.shuttle_payments; alter table public.shuttle_bookings drop column fare_due.
set search_path = public, extensions;

-- ======================= FARE DUE =======================
alter table public.shuttle_bookings add column fare_due numeric(12,2) not null default 0 check (fare_due >= 0);

create function app_private.shuttle_set_fare_due() returns trigger
language plpgsql security definer set search_path = '' as $$
declare d public.shuttle_operating_days%rowtype; v_dir text; v_n integer; v_from uuid; v_to uuid; v_price numeric;
begin
  if tg_op = 'UPDATE' and not (new.status = 'confirmed' and old.status is distinct from 'confirmed') then
    if new.fare_due is distinct from old.fare_due then raise exception 'the fare is fixed when the booking is confirmed' using errcode = '23514'; end if;
    return new;
  end if;
  if new.status <> 'confirmed' then return new; end if;
  if new.payment_mode = 'subscription' then new.fare_due := 0; return new; end if;
  select * into d from public.shuttle_operating_days x where x.id = new.day_id;
  select r.direction into v_dir from public.shuttle_runs r where r.id = new.run_id;
  v_n := jsonb_array_length(d.stations);
  v_from := ((d.stations -> (case when v_dir = 'forward' then new.from_pos else v_n - 1 - new.from_pos end)) ->> 'stop_id')::uuid;
  v_to := ((d.stations -> (case when v_dir = 'forward' then new.to_pos else v_n - 1 - new.to_pos end)) ->> 'stop_id')::uuid;
  select f.price into v_price from public.shuttle_fares f where f.company_id = new.company_id and f.service_id = d.service_id and f.from_stop_id = v_from and f.to_stop_id = v_to;
  new.fare_due := coalesce(v_price, 0) * new.seats;
  return new;
end $$;
revoke all on function app_private.shuttle_set_fare_due() from public, anon, authenticated;
create trigger shuttle_fare_due before insert or update on public.shuttle_bookings for each row execute function app_private.shuttle_set_fare_due();

-- ======================= LEDGER =======================
create table public.shuttle_payments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete restrict,
  booking_id uuid not null,
  kind text not null check (kind in ('collect', 'void')),
  amount numeric(12,2) not null check (amount > 0),
  method text not null check (method in ('cash', 'vodafone_cash', 'instapay')),
  collected_by uuid references public.profiles(id) on delete set null,
  collected_role text,
  collected_at timestamptz not null default now(),
  idempotency_key text not null check (length(idempotency_key) between 1 and 100),
  voids_payment_id uuid,
  reason text check (reason is null or length(reason) between 3 and 300),
  override boolean not null default false,
  unique (company_id, id),
  constraint shuttle_payments_key_uq unique (company_id, booking_id, idempotency_key),
  constraint shuttle_payments_booking_fk foreign key (company_id, booking_id) references public.shuttle_bookings(company_id, id) on delete restrict,
  constraint shuttle_payments_void_fk foreign key (company_id, voids_payment_id) references public.shuttle_payments(company_id, id) on delete restrict,
  constraint shuttle_payments_shape check ((kind = 'collect' and voids_payment_id is null and reason is null) or (kind = 'void' and voids_payment_id is not null and reason is not null))
);
create unique index shuttle_payments_void_once on public.shuttle_payments (voids_payment_id) where kind = 'void';      -- a payment is voided at most once
create index shuttle_payments_booking_idx on public.shuttle_payments (company_id, booking_id);
create index shuttle_payments_collector_idx on public.shuttle_payments (company_id, collected_by, collected_at);
create trigger "000_tenant_guard" before insert or update on public.shuttle_payments for each row execute function app_private.tenant_guard();
create trigger forbid_modify_row before update or delete on public.shuttle_payments for each row execute function app_private.forbid_modify();
create trigger forbid_modify_stmt before truncate on public.shuttle_payments for each statement execute function app_private.forbid_modify();
alter table public.shuttle_payments enable row level security;
revoke all on public.shuttle_payments from public, anon, authenticated;
grant select on public.shuttle_payments to authenticated;
create policy tenant_select on public.shuttle_payments for select to authenticated using (app_private.has_permission(company_id, 'shuttle.cash'));
create policy platform_select on public.shuttle_payments for select to authenticated using (app_private.is_platform_user());

create function app_private.shuttle_balance(p_booking uuid) returns table (due numeric, collected numeric, balance numeric)
language sql stable security definer set search_path = '' as $$
  select b.fare_due, coalesce(c.net, 0.00), b.fare_due - coalesce(c.net, 0.00)
  from public.shuttle_bookings b
  left join lateral (select sum(case p.kind when 'collect' then p.amount else -p.amount end) as net from public.shuttle_payments p where p.booking_id = b.id) c on true
  where b.id = p_booking
$$;
revoke all on function app_private.shuttle_balance(uuid) from public, anon, authenticated;

-- ======================= COLLECT =======================
create function public.shuttle_collect_payment(p_booking_id uuid, p_amount numeric, p_method text, p_key text, p_override boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_company uuid; v_run uuid; v_session uuid; b public.shuttle_bookings%rowtype; v_old public.shuttle_payments%rowtype; v_pid uuid;
  v_due numeric; v_col numeric; v_bal numeric; v_out text; v_manager boolean; ps public.company_payment_settings%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or p_booking_id is null or p_amount is null or p_override is null or p_amount <= 0 or p_amount > 100000 or scale(p_amount) > 2
     or p_method is null or p_method not in ('cash', 'vodafone_cash', 'instapay') then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id, x.run_id into v_company, v_run from public.shuttle_bookings x where x.id = p_booking_id;
  select r.session_id into v_session from public.shuttle_runs r where r.id = v_run;
  if v_company is null or not (app_private.has_permission(v_company, 'shuttle.cash')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, v_session))) then      -- authorize BEFORE the lock
    raise exception 'booking not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.collect');
  select * into b from public.shuttle_bookings x where x.id = p_booking_id for update;
  select * into v_old from public.shuttle_payments p where p.company_id = v_company and p.booking_id = b.id and p.idempotency_key = v_key;
  if found then
    if v_old.kind <> 'collect' or v_old.amount <> p_amount or v_old.method <> p_method then raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    select bl.due, bl.collected, bl.balance into v_due, v_col, v_bal from app_private.shuttle_balance(b.id) bl;
    return jsonb_build_object('outcome', 'collected', 'payment_id', v_old.id, 'amount', v_old.amount, 'method', v_old.method, 'due', v_due, 'collected', v_col, 'balance', v_bal, 'replayed', true);
  end if;
  select bl.due, bl.collected, bl.balance into v_due, v_col, v_bal from app_private.shuttle_balance(b.id) bl;
  v_manager := p_override and app_private.has_permission(v_company, 'shuttle.config');
  select * into ps from public.company_payment_settings s where s.company_id = v_company;

  if b.payment_mode = 'subscription' then v_out := 'pass_booking';
  elsif b.status not in ('boarded', 'completed') then v_out := 'not_boarded';
  elsif p_method = 'vodafone_cash' and ps.vodafone_cash_number is null then v_out := 'method_unavailable';
  elsif p_method = 'instapay' and ps.instapay_address is null then v_out := 'method_unavailable';
  elsif v_bal <= 0 then v_out := 'already_paid';
  elsif p_amount > v_bal and not v_manager then v_out := 'over_collection';
  end if;
  if v_out is not null then
    return jsonb_build_object('outcome', v_out, 'due', v_due, 'collected', v_col, 'balance', v_bal, 'status', b.status, 'replayed', false);
  end if;

  insert into public.shuttle_payments (company_id, booking_id, kind, amount, method, collected_by, collected_role, idempotency_key, override)
  values (v_company, b.id, 'collect', p_amount, p_method, auth.uid(), app_private.shuttle_actor_role(v_company), v_key, p_amount > v_bal) returning id into v_pid;
  perform app_private.write_audit('company_user', v_company, 'shuttle_payment.collected', 'shuttle_payment', v_pid,
    jsonb_build_object('booking_id', b.id, 'amount', p_amount, 'method', p_method, 'override', p_amount > v_bal));
  return jsonb_build_object('outcome', 'collected', 'payment_id', v_pid, 'amount', p_amount, 'method', p_method, 'due', v_due, 'collected', v_col + p_amount, 'balance', v_bal - p_amount, 'replayed', false);
end $$;

-- ======================= VOID =======================
create function public.shuttle_void_payment(p_payment_id uuid, p_reason text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, '')); v_company uuid; v_booking uuid; pay public.shuttle_payments%rowtype; v_old public.shuttle_payments%rowtype;
  v_vid uuid; v_due numeric; v_col numeric; v_bal numeric;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or p_payment_id is null or length(v_reason) not between 3 and 300 or v_reason ~ '[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]' then
    raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id, x.booking_id into v_company, v_booking from public.shuttle_payments x where x.id = p_payment_id;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.config') then raise exception 'payment not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.collect');
  perform 1 from public.shuttle_bookings x where x.id = v_booking for update;
  select * into pay from public.shuttle_payments x where x.id = p_payment_id;
  select * into v_old from public.shuttle_payments p where p.company_id = v_company and p.booking_id = v_booking and p.idempotency_key = v_key;
  if found then
    if v_old.kind <> 'void' or v_old.voids_payment_id <> p_payment_id then raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    select bl.due, bl.collected, bl.balance into v_due, v_col, v_bal from app_private.shuttle_balance(v_booking) bl;
    return jsonb_build_object('outcome', 'voided', 'void_id', v_old.id, 'due', v_due, 'collected', v_col, 'balance', v_bal, 'replayed', true);
  end if;
  select bl.due, bl.collected, bl.balance into v_due, v_col, v_bal from app_private.shuttle_balance(v_booking) bl;
  if pay.kind <> 'collect' then raise exception 'only a collected payment can be voided' using errcode = '23514'; end if;
  if exists (select 1 from public.shuttle_payments p where p.voids_payment_id = pay.id) then
    return jsonb_build_object('outcome', 'already_voided', 'due', v_due, 'collected', v_col, 'balance', v_bal, 'replayed', false); end if;
  insert into public.shuttle_payments (company_id, booking_id, kind, amount, method, collected_by, collected_role, idempotency_key, voids_payment_id, reason)
  values (v_company, v_booking, 'void', pay.amount, pay.method, auth.uid(), app_private.shuttle_actor_role(v_company), v_key, pay.id, v_reason) returning id into v_vid;
  perform app_private.write_audit('company_user', v_company, 'shuttle_payment.voided', 'shuttle_payment', pay.id, jsonb_build_object('booking_id', v_booking, 'amount', pay.amount, 'reason', v_reason));
  return jsonb_build_object('outcome', 'voided', 'void_id', v_vid, 'due', v_due, 'collected', v_col - pay.amount, 'balance', v_bal + pay.amount, 'replayed', false);
end $$;

-- ======================= UNPAID LIST (office) =======================
create function public.shuttle_unpaid(p_service_id uuid, p_date date default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_svc public.shuttle_services%rowtype; v_tz text; v_date date; d public.shuttle_operating_days%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select * into v_svc from public.shuttle_services s where s.id = p_service_id;
  if not found or not app_private.has_permission(v_svc.company_id, 'shuttle.cash') then raise exception 'service not found' using errcode = 'P0002'; end if;
  select coalesce(cs.timezone, 'UTC') into v_tz from public.company_settings cs where cs.company_id = v_svc.company_id;
  v_date := coalesce(p_date, (now() at time zone coalesce(v_tz, 'UTC'))::date);
  select * into d from public.shuttle_operating_days z where z.service_id = p_service_id and z.service_date = v_date;
  if not found then return jsonb_build_object('service_date', v_date, 'day', null, 'totals', null, 'by_collector', '[]'::jsonb, 'unpaid', '[]'::jsonb); end if;
  return jsonb_build_object('service_date', v_date, 'day', jsonb_build_object('id', d.id, 'status', d.status),
    'totals', (select jsonb_build_object('due', coalesce(sum(b.fare_due), 0), 'collected', coalesce(sum(bl.collected), 0), 'outstanding', coalesce(sum(b.fare_due - bl.collected), 0),
                  'pass_bookings', count(*) filter (where b.payment_mode = 'subscription'))
                from public.shuttle_bookings b cross join lateral app_private.shuttle_balance(b.id) bl
                where b.day_id = d.id and b.status in ('boarded', 'completed')),
    'by_collector', coalesce((select jsonb_agg(jsonb_build_object('user_id', c.uid, 'name', pr.full_name, 'role', c.role, 'collected', c.net) order by pr.full_name)
                from (select p.collected_by as uid, max(p.collected_role) as role, sum(case p.kind when 'collect' then p.amount else -p.amount end) as net
                        from public.shuttle_payments p join public.shuttle_bookings b on b.id = p.booking_id where b.day_id = d.id group by p.collected_by) c
                left join public.profiles pr on pr.id = c.uid), '[]'::jsonb),
    'unpaid', coalesce((select jsonb_agg(jsonb_build_object('booking_id', b.id, 'passenger', cu.full_name, 'seats', b.seats, 'run_no', r.run_no,
                  'from_name', app_private.shuttle_station_name(d.stations, r.direction, b.from_pos), 'to_name', app_private.shuttle_station_name(d.stations, r.direction, b.to_pos),
                  'due', bl.due, 'collected', bl.collected, 'balance', bl.balance) order by b.requested_at, b.id)
                from public.shuttle_bookings b join public.shuttle_runs r on r.id = b.run_id cross join lateral app_private.shuttle_balance(b.id) bl
                left join public.customers cu on cu.company_id = b.company_id and cu.id = b.customer_id
                where b.day_id = d.id and b.status = 'completed' and b.payment_mode = 'cash' and bl.balance > 0), '[]'::jsonb));
end $$;

-- ======================= DRIVER'S CASH LIST (own session, no phone) =======================
create function public.shuttle_driver_cash(p_session uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_company uuid; s public.shuttle_vehicle_sessions%rowtype; d public.shuttle_operating_days%rowtype; r public.shuttle_runs%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select x.company_id into v_company from public.shuttle_vehicle_sessions x where x.id = p_session;
  if v_company is null or not (app_private.has_permission(v_company, 'shuttle.operate')
       or (app_private.has_permission(v_company, 'shuttle.drive') and app_private.is_my_shuttle_driver(v_company, p_session))) then
    raise exception 'session not found' using errcode = 'P0002'; end if;
  select * into s from public.shuttle_vehicle_sessions x where x.id = p_session;
  select * into d from public.shuttle_operating_days x where x.id = s.day_id;
  select * into r from public.shuttle_runs x where x.id = s.current_run_id;
  return jsonb_build_object('session_id', s.id, 'run_no', r.run_no, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object('booking_id', b.id, 'passenger', cu.full_name, 'seats', b.seats, 'status', b.status,
             'to_name', app_private.shuttle_station_name(d.stations, r.direction, b.to_pos), 'due', bl.due, 'collected', bl.collected, 'balance', bl.balance,
             'due_now', b.status = 'completed') order by (b.status = 'completed') desc, b.to_pos, b.id)
    from public.shuttle_bookings b cross join lateral app_private.shuttle_balance(b.id) bl
    left join public.customers cu on cu.company_id = b.company_id and cu.id = b.customer_id
    where b.run_id = r.id and b.status in ('boarded', 'completed') and b.payment_mode = 'cash' and bl.due > 0), '[]'::jsonb));
end $$;

revoke all on function public.shuttle_collect_payment(uuid, numeric, text, text, boolean), public.shuttle_void_payment(uuid, text, text), public.shuttle_unpaid(uuid, date),
  public.shuttle_driver_cash(uuid) from public, anon;
grant execute on function public.shuttle_collect_payment(uuid, numeric, text, text, boolean), public.shuttle_void_payment(uuid, text, text), public.shuttle_unpaid(uuid, date),
  public.shuttle_driver_cash(uuid) to authenticated;
