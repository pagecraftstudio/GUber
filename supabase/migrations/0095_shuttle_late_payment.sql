-- 0095: Continuous Shuttle S8e - a passenger who pays AFTER the ride's day was reconciled.
-- Until now a payment on a reconciled day was refused (23514, cash is locked) and there was no way to record it.
-- Rule: the office (shuttle.cash) records it with shuttle_collect_late_payment. The payment stays on the booking (balance is right) but its CASH is counted on the next
-- open or closed (not yet reconciled) day of the SAME service (payments.ledger_day_id), so the next reconcile expects that money. The reconciled day is never touched.
-- Outcomes: collected | not_reconciled (use the normal collect) | no_open_day (open the next day first) | not_boarded | pass_booking | method_unavailable | already_paid | over_collection.
-- Not supported (shortcut): voiding a late payment (the void has no ledger day, so the guard refuses it once the booking's day is reconciled); no manager override; drivers cannot record a late payment.
-- ROLLBACK: drop function public.shuttle_collect_late_payment(uuid, numeric, text, text); restore shuttle_payment_day_guard / shuttle_cash_expected / shuttle_day_totals from 0093;
--           alter table public.shuttle_payments drop column ledger_day_id;   -- only while no late payment exists
-- RUNNER NOTE: apply after 0093.
set search_path = public, extensions;

alter table public.shuttle_payments add column ledger_day_id uuid references public.shuttle_operating_days(id) on delete restrict;
create index shuttle_payments_ledger_day_idx on public.shuttle_payments (ledger_day_id) where ledger_day_id is not null;

-- the day a payment's cash belongs to: its ledger day when set, otherwise the booking's day
create or replace function app_private.shuttle_payment_day_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_status text;
begin
  select d.status into v_status from public.shuttle_operating_days d
   where d.company_id = new.company_id
     and d.id = coalesce(new.ledger_day_id, (select b.day_id from public.shuttle_bookings b where b.company_id = new.company_id and b.id = new.booking_id))
     for share of d;                                                                    -- serialises with shuttle_reconcile_day
  if v_status = 'reconciled' then raise exception 'shuttle day is reconciled: cash is locked' using errcode = '23514'; end if;
  return new;
end $$;

create or replace function app_private.shuttle_cash_expected(p_day uuid) returns table (collector_id uuid, collector_name text, collector_role text, method text, expected numeric)
language sql stable security definer set search_path = '' as $$
  select o.collected_by, max(pr.full_name), max(o.collected_role), p.method, sum(case p.kind when 'collect' then p.amount else -p.amount end)
    from public.shuttle_payments p
    join public.shuttle_bookings b on b.company_id = p.company_id and b.id = p.booking_id
    join public.shuttle_payments o on o.company_id = p.company_id and o.id = coalesce(p.voids_payment_id, p.id)
    left join public.profiles pr on pr.id = o.collected_by
   where coalesce(o.ledger_day_id, b.day_id) = p_day
   group by o.collected_by, p.method
  having sum(case p.kind when 'collect' then p.amount else -p.amount end) <> 0
$$;

create or replace function app_private.shuttle_day_totals(p_day uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'due', coalesce((select sum(b.fare_due) from public.shuttle_bookings b where b.day_id = p_day and b.status in ('boarded', 'completed')), 0),
    'collected', coalesce((select sum(case p.kind when 'collect' then p.amount else -p.amount end) from public.shuttle_payments p
                             join public.shuttle_bookings b on b.company_id = p.company_id and b.id = p.booking_id
                             join public.shuttle_payments o on o.company_id = p.company_id and o.id = coalesce(p.voids_payment_id, p.id)
                            where coalesce(o.ledger_day_id, b.day_id) = p_day), 0),
    'outstanding', coalesce((select sum(bl.balance) from public.shuttle_bookings b cross join lateral app_private.shuttle_balance(b.id) bl
                              where b.day_id = p_day and b.status = 'completed' and b.payment_mode = 'cash' and bl.balance > 0), 0),
    'pass_bookings', (select count(*) from public.shuttle_bookings b where b.day_id = p_day and b.status in ('boarded', 'completed') and b.payment_mode = 'subscription'),
    'unpaid_bookings', (select count(*) from public.shuttle_bookings b cross join lateral app_private.shuttle_balance(b.id) bl
                         where b.day_id = p_day and b.status = 'completed' and b.payment_mode = 'cash' and bl.balance > 0))
$$;

create function public.shuttle_collect_late_payment(p_booking_id uuid, p_amount numeric, p_method text, p_key text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := btrim(coalesce(p_key, '')); v_company uuid; b public.shuttle_bookings%rowtype; v_old public.shuttle_payments%rowtype; v_pid uuid;
  v_due numeric; v_col numeric; v_bal numeric; v_out text; ps public.company_payment_settings%rowtype; bd public.shuttle_operating_days%rowtype; v_target uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or p_booking_id is null or p_amount is null or p_amount <= 0 or p_amount > 100000 or scale(p_amount) > 2
     or p_method is null or p_method not in ('cash', 'vodafone_cash', 'instapay') then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id into v_company from public.shuttle_bookings x where x.id = p_booking_id;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.cash') then raise exception 'booking not found' using errcode = 'P0002'; end if;   -- authorize BEFORE the lock
  perform app_private.rate_limit_hit('shuttle.collect');
  select * into b from public.shuttle_bookings x where x.id = p_booking_id for update;
  select * into v_old from public.shuttle_payments p where p.company_id = v_company and p.booking_id = b.id and p.idempotency_key = v_key;
  select bl.due, bl.collected, bl.balance into v_due, v_col, v_bal from app_private.shuttle_balance(b.id) bl;
  if v_old.id is not null then
    if v_old.kind <> 'collect' or v_old.amount <> p_amount or v_old.method <> p_method or v_old.ledger_day_id is null then raise exception 'idempotency key already used by another action' using errcode = '22023'; end if;
    return jsonb_build_object('outcome', 'collected', 'payment_id', v_old.id, 'amount', v_old.amount, 'method', v_old.method, 'ledger_day_id', v_old.ledger_day_id, 'due', v_due, 'collected', v_col, 'balance', v_bal, 'replayed', true);
  end if;
  select * into bd from public.shuttle_operating_days d where d.company_id = v_company and d.id = b.day_id;
  select * into ps from public.company_payment_settings s where s.company_id = v_company;

  if bd.status <> 'reconciled' then v_out := 'not_reconciled';
  elsif b.payment_mode = 'subscription' then v_out := 'pass_booking';
  elsif b.status <> 'completed' then v_out := 'not_boarded';
  elsif p_method = 'vodafone_cash' and ps.vodafone_cash_number is null then v_out := 'method_unavailable';
  elsif p_method = 'instapay' and ps.instapay_address is null then v_out := 'method_unavailable';
  elsif v_bal <= 0 then v_out := 'already_paid';
  elsif p_amount > v_bal then v_out := 'over_collection';
  end if;
  if v_out is null then
    select d.id into v_target from public.shuttle_operating_days d
     where d.company_id = v_company and d.service_id = bd.service_id and d.status in ('open', 'closed') and d.service_date > bd.service_date
     order by d.service_date limit 1 for share of d;                                    -- serialises with shuttle_reconcile_day of that day
    if v_target is null then v_out := 'no_open_day'; end if;
  end if;
  if v_out is not null then
    return jsonb_build_object('outcome', v_out, 'due', v_due, 'collected', v_col, 'balance', v_bal, 'status', b.status, 'replayed', false);
  end if;

  insert into public.shuttle_payments (company_id, booking_id, kind, amount, method, collected_by, collected_role, idempotency_key, ledger_day_id)
  values (v_company, b.id, 'collect', p_amount, p_method, auth.uid(), app_private.shuttle_actor_role(v_company), v_key, v_target) returning id into v_pid;
  perform app_private.write_audit('company_user', v_company, 'shuttle_payment.collected_late', 'shuttle_payment', v_pid,
    jsonb_build_object('booking_id', b.id, 'amount', p_amount, 'method', p_method, 'booking_day_id', b.day_id, 'ledger_day_id', v_target));
  return jsonb_build_object('outcome', 'collected', 'payment_id', v_pid, 'amount', p_amount, 'method', p_method, 'ledger_day_id', v_target,
                            'due', v_due, 'collected', v_col + p_amount, 'balance', v_bal - p_amount, 'replayed', false);
end $$;

revoke all on function public.shuttle_collect_late_payment(uuid, numeric, text, text) from public, anon;
grant execute on function public.shuttle_collect_late_payment(uuid, numeric, text, text) to authenticated;
