-- 0138: booking payment ledger (finance system, Phase 1a).
--
-- Why: bookings.amount_paid is one editable number with no date, method or history, so no cash-by-day, by-method or audit-grade
-- report can be built on it. 0032 said a ledger could feed it later; this is that ledger.
--
-- Decisions
--  * booking_payments (empty until now) becomes an APPEND-ONLY ledger. kind: 'payment' (money in), 'refund' (money out),
--    'opening' (balance that existed before this migration, dated at the booking's creation time). amount is always > 0; the kind gives the sign.
--  * Every change to bookings.amount_paid, by any RPC now or in the future, writes one ledger row through an AFTER trigger in the same
--    transaction. No RPC is changed, so no code path can bypass it. SUM(payment+opening) - SUM(refund) = bookings.amount_paid, always (tested).
--  * Method is 'other' unless the writer sets the transaction-local setting app.payment_method to a valid method (cash, card, wallet,
--    bank_transfer). A follow-up can let staff pick the method in the UI.
--  * Rows cannot be updated or deleted by anyone, including the owner role: a correction is a new row.
--  * Read access is unchanged (bookings.read). Finance permissions arrive in Phase 1b.
--
-- ROLLBACK:
--   drop trigger if exists booking_payment_ledger on public.bookings;
--   drop trigger if exists booking_payments_append_only on public.booking_payments;
--   drop function if exists app_private.booking_payment_ledger(), app_private.booking_payments_append_only();
--   delete from public.booking_payments where kind in ('opening') ;  -- (trigger already dropped)
--   alter table public.booking_payments drop column if exists kind;
set search_path = public, extensions;

alter table booking_payments add column kind text not null default 'payment' check (kind in ('payment', 'refund', 'opening'));
create index booking_payments_company_paid_idx on booking_payments (company_id, paid_at desc);

-- opening balances (one row per booking that already has money recorded)
insert into booking_payments (company_id, booking_id, amount, currency, method, status, kind, paid_at)
select b.company_id, b.id, b.amount_paid, b.currency, 'other', 'succeeded', 'opening', b.created_at
from bookings b
where b.amount_paid > 0
  and not exists (select 1 from booking_payments p where p.booking_id = b.id);

create or replace function app_private.booking_payments_append_only() returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'the payment ledger is append-only: add a correcting entry instead' using errcode = '23514';
end $$;
create trigger booking_payments_append_only before update or delete on booking_payments
  for each row execute function app_private.booking_payments_append_only();

create or replace function app_private.booking_payment_ledger() returns trigger language plpgsql security definer set search_path = '' as $$
declare v_delta numeric(12,2); v_method text;
begin
  v_delta := new.amount_paid - case when tg_op = 'INSERT' then 0 else old.amount_paid end;
  if v_delta = 0 then return new; end if;
  v_method := coalesce(nullif(current_setting('app.payment_method', true), ''), 'other');
  if v_method not in ('cash', 'card', 'wallet', 'bank_transfer', 'other') then v_method := 'other'; end if;
  insert into public.booking_payments (company_id, booking_id, amount, currency, method, status, kind, recorded_by, paid_at)
  values (new.company_id, new.id, abs(v_delta), new.currency, v_method, 'succeeded', case when v_delta > 0 then 'payment' else 'refund' end, auth.uid(), now());
  return new;
end $$;
revoke all on function app_private.booking_payment_ledger() from public, anon, authenticated;
create trigger booking_payment_ledger after insert or update of amount_paid on bookings
  for each row execute function app_private.booking_payment_ledger();
