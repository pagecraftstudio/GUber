-- 0115: bags, Phase 3 (passenger side). Requires 0113.
-- WHAT: a passenger declares bags_count when booking. create_my_booking and create_my_round_trip_booking (and their app_private impls) gain a LAST
--   parameter p_bags integer default 0. The impl bodies are the LIVE production definitions with exactly three changes each: the parameter, a
--   'bags >= 0' check, and bags_count in the INSERT (a round trip gives both legs the same count). The per-passenger limit and the trip capacity
--   are enforced by the 0113 trigger, so this file adds no second copy of those rules. Old signatures are dropped (a defaulted extra parameter
--   would otherwise leave two overloads and make short calls ambiguous); EXECUTE grants are restored as authenticated-only like before.
--   public_trip_bag_info(uuid[]): per public trip, what the booking form needs (max bags per passenger, bags left, bag-only offer and price).
-- NOT DONE: staff create_booking and the subscriber booking functions still book with 0 bags (a trip with zero bag capacity is unaffected).
-- ROLLBACK: restore the previous signatures from 0057/0058/0054/0030 and drop function public.public_trip_bag_info(uuid[]).
drop function public.create_my_booking(uuid, integer, text, text, text, text, text, uuid, uuid, text, text);
drop function app_private.create_my_booking_impl(uuid, integer, text, text, text, text, text, uuid, uuid, text, text);
drop function public.create_my_round_trip_booking(uuid, uuid, integer, text, text, text, text, text, uuid, uuid, uuid, uuid, text, text);
drop function app_private.create_my_round_trip_booking_impl(uuid, uuid, integer, text, text, text, text, text, uuid, uuid, uuid, uuid, text, text);

CREATE OR REPLACE FUNCTION app_private.create_my_booking_impl(p_trip_id uuid, p_seats integer, p_full_name text, p_phone text, p_email text DEFAULT NULL::text, p_university text DEFAULT NULL::text, p_student_id text DEFAULT NULL::text, p_pickup_stop_id uuid DEFAULT NULL::uuid, p_dropoff_stop_id uuid DEFAULT NULL::uuid, p_idempotency_key text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_bags integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_company uuid; v_trip public.trips%rowtype; v_set public.company_settings%rowtype;
  v_name text := trim(coalesce(p_full_name, ''));
  v_phone text := app_private.normalize_phone(p_phone);
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
  v_key text := nullif(trim(coalesce(p_idempotency_key, '')), '');
  v_notes text := nullif(trim(coalesce(p_notes, '')), '');
  v_replay jsonb; v_pay public.company_payment_settings%rowtype; v_status text; v_due timestamptz;   -- P2
  v_cust uuid; v_id uuid; v_ref text; v_attempt int := 0;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if not exists (select 1 from public.profiles p where p.id = v_uid and p.is_active) then
    raise exception 'account disabled' using errcode = '42501'; end if;

  -- P2: company comes from the trip. Hidden / unknown / not-public trips all answer the same way.
  select t.company_id into v_company from public.trips t where t.id = p_trip_id;
  if v_company is null or not app_private.is_trip_public(p_trip_id) then
    raise exception 'trip not found' using errcode = 'P0002'; end if;

  if length(v_name) < 1 or length(v_name) > 120 then raise exception 'invalid customer name' using errcode = '22023'; end if;
  if v_phone is null then raise exception 'invalid phone number: must be international format (E.164)' using errcode = '22023'; end if;
  if v_email is not null and (v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(v_email) > 254) then
    raise exception 'invalid email' using errcode = '22023'; end if;
  if p_seats is null or p_seats < 1 then raise exception 'invalid seats' using errcode = '22023'; end if;
  if p_bags is null or p_bags < 0 then raise exception 'invalid bags' using errcode = '22023'; end if;
  if v_key is not null and length(v_key) > 128 then raise exception 'invalid idempotency key' using errcode = '22023'; end if;
  if length(coalesce(p_notes, '')) > 1000 or length(coalesce(p_university, '')) > 200 or length(coalesce(p_student_id, '')) > 100 then
    raise exception 'input too long' using errcode = '22023'; end if;

  if v_key is not null then
    -- D1: identical retries queue here, so the second one always finds the first one's committed booking.
    perform pg_advisory_xact_lock(hashtextextended(v_company::text || ':' || v_key, 0));
    v_replay := app_private.my_booking_replay(v_company, v_key, p_trip_id, p_seats, p_pickup_stop_id, p_dropoff_stop_id, v_notes);
    if v_replay is not null then return v_replay; end if;
  end if;

  -- P4: serialise on the trip row (same order as 0010: trip -> booking)
  select * into v_trip from public.trips t where t.id = p_trip_id and t.company_id = v_company for update;
  if not found or not app_private.is_trip_public(p_trip_id) then
    raise exception 'trip not found' using errcode = 'P0002'; end if;

  -- same key may have committed (via another path) while we waited for the trip lock; 0010 rechecks here too
  if v_key is not null then
    v_replay := app_private.my_booking_replay(v_company, v_key, p_trip_id, p_seats, p_pickup_stop_id, p_dropoff_stop_id, v_notes);
    if v_replay is not null then return v_replay; end if;
  end if;

  select * into v_set from public.company_settings s where s.company_id = v_company;
  select * into v_pay from public.company_payment_settings ps where ps.company_id = v_company;   -- P2

  if p_seats > v_set.max_seats_per_booking then raise exception 'seats per booking exceeded' using errcode = '23514'; end if;
  if v_trip.capacity - v_trip.seats_booked < p_seats then
    raise exception 'not enough seats available' using errcode = '23514',
      hint = format('available=%s', v_trip.capacity - v_trip.seats_booked);
  end if;
  if p_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_pickup_stop_id
       and s.company_id = v_company and s.route_id = v_trip.route_id and s.is_active and s.stop_type in ('pickup','both')) then
    raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_dropoff_stop_id
       and s.company_id = v_company and s.route_id = v_trip.route_id and s.is_active and s.stop_type in ('dropoff','both')) then
    raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;

  -- P3: reuse MY customer row in this company, else create one linked to me. Never attach a pre-existing phone row.
  select c.id into v_cust from public.customers c
   where c.company_id = v_company and c.user_id = v_uid and c.deleted_at is null;
  if v_cust is null then
    if exists (select 1 from public.customers c where c.company_id = v_company and c.phone = v_phone and c.deleted_at is null) then
      raise exception 'phone already registered for this company: verify your phone to link it' using errcode = '23505';
    end if;
    insert into public.customers (company_id, user_id, full_name, phone, email, university, student_id)
    values (v_company, v_uid, v_name, v_phone, v_email, nullif(trim(coalesce(p_university, '')), ''), nullif(trim(coalesce(p_student_id, '')), ''))
    returning id into v_cust;
  end if;

  -- P2: a pay-first company and something to pay -> pending with a deadline (seats held; tickets come when staff confirm the payment)
  if coalesce(v_pay.require_prepayment, false) and v_trip.price * p_seats > 0 then
    v_status := 'pending'; v_due := now() + make_interval(hours => v_pay.payment_deadline_hours);
  else
    v_status := 'confirmed'; v_due := null;
  end if;

  loop
    v_attempt := v_attempt + 1;
    v_ref := app_private.new_booking_reference();
    begin
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count, bags_count,
                                   unit_price, total_amount, currency, status, payment_status, source, idempotency_key, notes, created_by, payment_due_at)
      values (v_company, v_ref, p_trip_id, v_cust, p_pickup_stop_id, p_dropoff_stop_id, p_seats, p_bags,
              v_trip.price, v_trip.price * p_seats, v_set.currency, v_status, 'unpaid', 'web', v_key, v_notes, v_uid, v_due)
      returning id into v_id;
      exit;
    exception when unique_violation then
      if sqlerrm like '%bookings_idempotency_uq%' then
        -- D1 last line of defence: someone committed this key between our lookups and the insert (e.g. a retry on a
        -- different trip row). Re-read the winner: identical request -> replay, anything else -> neutral conflict.
        v_replay := app_private.my_booking_replay(v_company, v_key, p_trip_id, p_seats, p_pickup_stop_id, p_dropoff_stop_id, v_notes);
        if v_replay is not null then return v_replay; end if;
        raise exception 'idempotency key reused with a different request' using errcode = '23505';
      end if;
      if v_attempt >= 8 then raise; end if;      -- reference collision: try another code
    end;
  end loop;

  perform app_private.write_audit('customer', v_company, 'booking.created', 'booking', v_id,
    jsonb_build_object('trip_id', p_trip_id, 'seats', p_seats, 'reference', v_ref, 'source', 'web', 'status', v_status));
  return jsonb_build_object('id', v_id, 'reference', v_ref, 'status', v_status, 'trip_id', p_trip_id,
    'seats_count', p_seats, 'unit_price', v_trip.price, 'total_amount', v_trip.price * p_seats,
    'currency', v_set.currency, 'payment_due_at', v_due, 'idempotent_replay', false);
end $function$;
revoke all on function app_private.create_my_booking_impl(uuid, integer, text, text, text, text, text, uuid, uuid, text, text, integer) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION app_private.create_my_round_trip_booking_impl(p_outbound_trip_id uuid, p_return_trip_id uuid, p_seats integer, p_full_name text, p_phone text, p_email text, p_university text, p_student_id text, p_pickup_stop_id uuid, p_dropoff_stop_id uuid, p_return_pickup_stop_id uuid, p_return_dropoff_stop_id uuid, p_idempotency_key text, p_notes text, p_bags integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid(); v_company uuid; v_out public.trips%rowtype; v_ret public.trips%rowtype; v_set public.company_settings%rowtype;
  v_name text := trim(coalesce(p_full_name, '')); v_phone text := app_private.normalize_phone(p_phone);
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), ''); v_key text := nullif(trim(coalesce(p_idempotency_key, '')), '');
  v_notes text := nullif(trim(coalesce(p_notes, '')), '');
  v_ob public.bookings%rowtype; v_rb public.bookings%rowtype; v_cust uuid; v_group uuid := gen_random_uuid();
  v_out_share numeric(12,2); v_ret_share numeric(12,2); v_oid uuid; v_rid uuid; v_oref text; v_rref text; v_attempt int := 0;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if not exists (select 1 from public.profiles p where p.id = v_uid and p.is_active) then
    raise exception 'account disabled' using errcode = '42501'; end if;
  if p_outbound_trip_id is null or p_return_trip_id is null or p_outbound_trip_id = p_return_trip_id then
    raise exception 'trip not found' using errcode = 'P0002'; end if;

  -- company from the OUTBOUND trip; the return trip must be one of ITS return options (same company, linked, offered)
  select t.company_id into v_company from public.trips t where t.id = p_outbound_trip_id;
  if v_company is null or not app_private.is_trip_public(p_outbound_trip_id) or not exists (
       select 1 from public.trips r join public.trips o on o.id = r.outbound_trip_id and o.company_id = r.company_id
        where r.id = p_return_trip_id and o.id = p_outbound_trip_id and o.company_id = v_company and o.round_trip_price is not null)
     or not app_private.is_trip_public(p_return_trip_id) then
    raise exception 'trip not found' using errcode = 'P0002'; end if;

  if length(v_name) < 1 or length(v_name) > 120 then raise exception 'invalid customer name' using errcode = '22023'; end if;
  if v_phone is null then raise exception 'invalid phone number: must be international format (E.164)' using errcode = '22023'; end if;
  if v_email is not null and (v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(v_email) > 254) then
    raise exception 'invalid email' using errcode = '22023'; end if;
  if p_seats is null or p_seats < 1 then raise exception 'invalid seats' using errcode = '22023'; end if;
  if p_bags is null or p_bags < 0 then raise exception 'invalid bags' using errcode = '22023'; end if;
  if v_key is not null and length(v_key) > 120 then raise exception 'invalid idempotency key' using errcode = '22023'; end if;
  if length(coalesce(p_notes, '')) > 1000 or length(coalesce(p_university, '')) > 200 or length(coalesce(p_student_id, '')) > 100 then
    raise exception 'input too long' using errcode = '22023'; end if;

  if v_key is not null then
    perform pg_advisory_xact_lock(hashtextextended(v_company::text || ':' || v_key, 0));
    select * into v_ob from public.bookings b where b.company_id = v_company and b.idempotency_key = v_key;
    if found then
      select * into v_rb from public.bookings b where b.company_id = v_company and b.idempotency_key = v_key || ':return';
      if v_ob.customer_id not in (select app_private.my_customer_ids()) or v_ob.round_trip_group_id is null or v_rb.id is null
         or v_ob.trip_id <> p_outbound_trip_id or v_rb.trip_id <> p_return_trip_id or v_ob.seats_count <> p_seats
         or v_ob.pickup_stop_id  is distinct from p_pickup_stop_id  or v_ob.dropoff_stop_id is distinct from p_dropoff_stop_id
         or v_rb.pickup_stop_id  is distinct from p_return_pickup_stop_id or v_rb.dropoff_stop_id is distinct from p_return_dropoff_stop_id
         or v_ob.notes is distinct from v_notes then
        raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
      return app_private.round_trip_result(v_ob.round_trip_group_id, true);
    end if;
  end if;

  -- both trips, always in id order: the same order any other two-trip operation uses, so no lock cycle
  perform 1 from public.trips t where t.id in (p_outbound_trip_id, p_return_trip_id) and t.company_id = v_company order by t.id for update;
  select * into v_out from public.trips t where t.id = p_outbound_trip_id and t.company_id = v_company;
  select * into v_ret from public.trips t where t.id = p_return_trip_id and t.company_id = v_company;
  if v_out.id is null or v_ret.id is null or not app_private.is_trip_public(v_out.id) or not app_private.is_trip_public(v_ret.id)
     or v_ret.outbound_trip_id is distinct from v_out.id or v_out.round_trip_price is null then
    raise exception 'trip not found' using errcode = 'P0002'; end if;

  select * into v_set from public.company_settings s where s.company_id = v_company;
  if p_seats > v_set.max_seats_per_booking then raise exception 'seats per booking exceeded' using errcode = '23514'; end if;
  if v_out.capacity - v_out.seats_booked < p_seats or v_ret.capacity - v_ret.seats_booked < p_seats then
    raise exception 'not enough seats available' using errcode = '23514',
      hint = format('available=%s', least(v_out.capacity - v_out.seats_booked, v_ret.capacity - v_ret.seats_booked)); end if;
  if p_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_pickup_stop_id and s.company_id = v_company
       and s.route_id = v_out.route_id and s.is_active and s.stop_type in ('pickup','both')) then
    raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_dropoff_stop_id and s.company_id = v_company
       and s.route_id = v_out.route_id and s.is_active and s.stop_type in ('dropoff','both')) then
    raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_return_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_return_pickup_stop_id and s.company_id = v_company
       and s.route_id = v_ret.route_id and s.is_active and s.stop_type in ('pickup','both')) then
    raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_return_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_return_dropoff_stop_id and s.company_id = v_company
       and s.route_id = v_ret.route_id and s.is_active and s.stop_type in ('dropoff','both')) then
    raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;

  -- customer: same rules as create_my_booking (P3)
  select c.id into v_cust from public.customers c where c.company_id = v_company and c.user_id = v_uid and c.deleted_at is null;
  if v_cust is null then
    if exists (select 1 from public.customers c where c.company_id = v_company and c.phone = v_phone and c.deleted_at is null) then
      raise exception 'phone already registered for this company: verify your phone to link it' using errcode = '23505'; end if;
    insert into public.customers (company_id, user_id, full_name, phone, email, university, student_id)
    values (v_company, v_uid, v_name, v_phone, v_email, nullif(trim(coalesce(p_university, '')), ''), nullif(trim(coalesce(p_student_id, '')), ''))
    returning id into v_cust;
  end if;

  -- price split: proportional to the single-leg prices, remainder to the return leg (exact sum)
  v_out_share := case when v_out.price + v_ret.price = 0 then round(v_out.round_trip_price / 2, 2)
                      else round(v_out.round_trip_price * v_out.price / (v_out.price + v_ret.price), 2) end;
  v_ret_share := v_out.round_trip_price - v_out_share;

  loop
    v_attempt := v_attempt + 1;
    v_oref := app_private.new_booking_reference(); v_rref := app_private.new_booking_reference();
    begin
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count, bags_count, unit_price, total_amount,
                                   currency, status, payment_status, source, idempotency_key, notes, created_by, round_trip_group_id, trip_leg)
      values (v_company, v_oref, v_out.id, v_cust, p_pickup_stop_id, p_dropoff_stop_id, p_seats, p_bags, v_out_share, v_out_share * p_seats,
              v_set.currency, 'confirmed', 'unpaid', 'web', v_key, v_notes, v_uid, v_group, 'outbound')
      returning id into v_oid;
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count, bags_count, unit_price, total_amount,
                                   currency, status, payment_status, source, idempotency_key, notes, created_by, round_trip_group_id, trip_leg)
      values (v_company, v_rref, v_ret.id, v_cust, p_return_pickup_stop_id, p_return_dropoff_stop_id, p_seats, p_bags, v_ret_share, v_ret_share * p_seats,
              v_set.currency, 'confirmed', 'unpaid', 'web', case when v_key is null then null else v_key || ':return' end, v_notes, v_uid, v_group, 'return')
      returning id into v_rid;
      exit;
    exception when unique_violation then
      if sqlerrm like '%bookings_idempotency_uq%' then raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
      if v_attempt >= 8 then raise; end if;   -- reference collision: both inserts are rolled back with the sub-transaction, try again
    end;
  end loop;

  perform app_private.write_audit('customer', v_company, 'booking.created', 'booking', v_oid,
    jsonb_build_object('trip_id', v_out.id, 'seats', p_seats, 'reference', v_oref, 'source', 'web', 'round_trip_group', v_group, 'leg', 'outbound'));
  perform app_private.write_audit('customer', v_company, 'booking.created', 'booking', v_rid,
    jsonb_build_object('trip_id', v_ret.id, 'seats', p_seats, 'reference', v_rref, 'source', 'web', 'round_trip_group', v_group, 'leg', 'return'));
  return app_private.round_trip_result(v_group, false);
end $function$;
revoke all on function app_private.create_my_round_trip_booking_impl(uuid, uuid, integer, text, text, text, text, text, uuid, uuid, uuid, uuid, text, text, integer) from public, anon, authenticated;

create function public.create_my_booking(p_trip_id uuid, p_seats integer, p_full_name text, p_phone text, p_email text default null, p_university text default null,
  p_student_id text default null, p_pickup_stop_id uuid default null, p_dropoff_stop_id uuid default null, p_idempotency_key text default null, p_notes text default null, p_bags integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform app_private.rate_limit_hit('booking.create');
  -- a retry of a booking that already exists (same key, same caller) needs no new pass
  if p_idempotency_key is null or not exists (select 1 from public.bookings b where b.idempotency_key = p_idempotency_key and b.customer_id in (select app_private.my_customer_ids())) then
    perform app_private.consume_captcha_pass('booking');
  end if;
  return app_private.create_my_booking_impl(p_trip_id, p_seats, p_full_name, p_phone, p_email, p_university, p_student_id,
                                            p_pickup_stop_id, p_dropoff_stop_id, p_idempotency_key, p_notes, p_bags);
end $$;
create function public.create_my_round_trip_booking(p_outbound_trip_id uuid, p_return_trip_id uuid, p_seats integer, p_full_name text, p_phone text, p_email text default null, p_university text default null,
  p_student_id text default null, p_pickup_stop_id uuid default null, p_dropoff_stop_id uuid default null, p_return_pickup_stop_id uuid default null, p_return_dropoff_stop_id uuid default null,
  p_idempotency_key text default null, p_notes text default null, p_bags integer default 0)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform app_private.rate_limit_hit('booking.create');
  if p_idempotency_key is null or not exists (select 1 from public.bookings b where b.idempotency_key = p_idempotency_key and b.customer_id in (select app_private.my_customer_ids())) then
    perform app_private.consume_captcha_pass('booking');
  end if;
  return app_private.create_my_round_trip_booking_impl(p_outbound_trip_id, p_return_trip_id, p_seats, p_full_name, p_phone, p_email, p_university,
    p_student_id, p_pickup_stop_id, p_dropoff_stop_id, p_return_pickup_stop_id, p_return_dropoff_stop_id, p_idempotency_key, p_notes, p_bags);
end $$;
revoke all on function public.create_my_booking(uuid, integer, text, text, text, text, text, uuid, uuid, text, text, integer) from public, anon;
grant execute on function public.create_my_booking(uuid, integer, text, text, text, text, text, uuid, uuid, text, text, integer) to authenticated;
revoke all on function public.create_my_round_trip_booking(uuid, uuid, integer, text, text, text, text, text, uuid, uuid, uuid, uuid, text, text, integer) from public, anon;
grant execute on function public.create_my_round_trip_booking(uuid, uuid, integer, text, text, text, text, text, uuid, uuid, uuid, uuid, text, text, integer) to authenticated;

create function public.public_trip_bag_info(p_trip_ids uuid[])
returns table (trip_id uuid, max_bags_per_passenger smallint, bags_left integer, bag_only_enabled boolean, bag_only_price numeric)
language sql stable security definer set search_path = '' as $$
  select t.id, t.max_bags_per_passenger, greatest(t.bag_capacity - app_private.trip_bags_used(t.id), 0), t.bag_only_enabled, t.bag_only_price
  from public.trips t
  where t.id = any ((select coalesce(p_trip_ids, '{}'::uuid[]))[1:100])
    and app_private.is_trip_public(t.id) and app_private.has_live_subscription(t.company_id)
$$;
revoke all on function public.public_trip_bag_info(uuid[]) from public;
grant execute on function public.public_trip_bag_info(uuid[]) to anon, authenticated;
