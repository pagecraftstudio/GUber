-- 0120: bags, follow-up D. Subscriber bookings take a bag count (p_bags, default 0) on both subscriber RPCs.
-- WHAT: create_my_subscriber_trip_booking (one covered trip) and create_my_subscriber_booking (day booking, outbound + optional return) gain a last
--   parameter p_bags (validated 0..50, before the captcha pass is spent). The same count is stored on each leg; the 0113 trigger checks every leg
--   against its own trip (capacity, per-passenger max, no bag space when the trip has none), so one leg without room fails the whole booking.
-- Live definitions copied with 3 changes each: new parameter, validation, bags_count stored. Old signatures dropped (a defaulted extra parameter
--   would leave two overloads), authenticated-only grants repeated.
-- ROLLBACK: recreate the old signatures from 0055/0057 (single trip) and 0034/0058 (day booking), drop these.
set search_path = public, extensions;

drop function public.create_my_subscriber_trip_booking(uuid, uuid, uuid);
create function public.create_my_subscriber_trip_booking(p_trip_id uuid, p_pickup_stop_id uuid DEFAULT NULL::uuid, p_dropoff_stop_id uuid DEFAULT NULL::uuid, p_bags integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid(); v_cov record; v_s public.route_subscriptions%rowtype; v_t public.trips%rowtype; v_cust uuid;
  v_id uuid; v_ref text; v_attempt int := 0; v_bags integer := coalesce(p_bags, 0);
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if v_bags < 0 or v_bags > 50 then raise exception 'invalid bags' using errcode = '22023'; end if;
  perform app_private.rate_limit_hit('booking.create');
  perform app_private.consume_captcha_pass('booking');
  if not exists (select 1 from public.profiles p where p.id = v_uid and p.is_active) then raise exception 'account disabled' using errcode = '42501'; end if;
  select * into v_cov from app_private.trip_coverage(v_uid, p_trip_id);
  if v_cov.subscription_id is null then raise exception 'no subscription covers this trip' using errcode = 'P0002'; end if;
  -- serialise this member's bookings for the day, then decide again on the locked state (a double click cannot book twice)
  select * into v_s from public.route_subscriptions s where s.id = v_cov.subscription_id and s.user_id = v_uid and s.status = 'active' for update;
  if not found then raise exception 'no subscription covers this trip' using errcode = 'P0002'; end if;
  select * into v_cov from app_private.trip_coverage(v_uid, p_trip_id);
  if v_cov.subscription_id is null then raise exception 'no subscription covers this trip' using errcode = 'P0002'; end if;
  if not v_cov.available then raise exception 'already booked for this day' using errcode = '23505'; end if;
  select * into v_t from public.trips t where t.id = p_trip_id and t.company_id = v_s.company_id for update;
  if v_t.id is null or not app_private.is_trip_public(v_t.id) then raise exception 'trip not found' using errcode = 'P0002'; end if;
  if v_t.capacity - v_t.seats_booked < 1 then raise exception 'not enough seats available' using errcode = '23514'; end if;
  if p_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_pickup_stop_id and s.company_id = v_s.company_id
       and s.route_id = v_t.route_id and s.is_active and s.stop_type in ('pickup', 'both')) then
    raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_dropoff_stop_id and s.company_id = v_s.company_id
       and s.route_id = v_t.route_id and s.is_active and s.stop_type in ('dropoff', 'both')) then
    raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;

  select c.id into v_cust from public.customers c where c.company_id = v_s.company_id and c.user_id = v_uid and c.deleted_at is null;
  if v_cust is null then
    if exists (select 1 from public.customers c where c.company_id = v_s.company_id and c.phone = v_s.member_phone and c.deleted_at is null) then
      raise exception 'phone already registered for this company: verify your phone to link it' using errcode = '23505'; end if;
    insert into public.customers (company_id, user_id, full_name, phone) values (v_s.company_id, v_uid, v_s.member_name, v_s.member_phone) returning id into v_cust;
  end if;

  loop
    v_attempt := v_attempt + 1;
    v_ref := app_private.new_booking_reference();
    begin
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count, unit_price, total_amount,
                                   currency, status, payment_status, source, created_by, subscription_id, bags_count)
      values (v_s.company_id, v_ref, v_t.id, v_cust, p_pickup_stop_id, p_dropoff_stop_id, 1, 0, 0, v_s.currency, 'confirmed', 'paid', 'web', v_uid, v_s.id, v_bags)
      returning id into v_id;
      exit;
    exception when unique_violation then
      if v_attempt >= 8 then raise; end if;
    end;
  end loop;

  perform app_private.write_audit('customer', v_s.company_id, 'booking.created', 'booking', v_id,
    jsonb_build_object('trip_id', v_t.id, 'seats', 1, 'bags', v_bags, 'reference', v_ref, 'source', 'web', 'subscription_id', v_s.id, 'leg', v_cov.leg));
  return jsonb_build_object('id', v_id, 'reference', v_ref, 'status', 'confirmed', 'seats_count', 1, 'total_amount', 0, 'currency', v_s.currency,
                            'payment_due_at', null, 'leg', v_cov.leg, 'plan_name', v_cov.plan_name);
end $function$;
revoke all on function public.create_my_subscriber_trip_booking(uuid, uuid, uuid, integer) from public, anon;
grant execute on function public.create_my_subscriber_trip_booking(uuid, uuid, uuid, integer) to authenticated;

drop function public.create_my_subscriber_booking(uuid, uuid, uuid, uuid, uuid, uuid, uuid);
create function public.create_my_subscriber_booking(p_subscription_id uuid, p_outbound_trip_id uuid, p_return_trip_id uuid DEFAULT NULL::uuid, p_pickup_stop_id uuid DEFAULT NULL::uuid, p_dropoff_stop_id uuid DEFAULT NULL::uuid, p_return_pickup_stop_id uuid DEFAULT NULL::uuid, p_return_dropoff_stop_id uuid DEFAULT NULL::uuid, p_bags integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid(); v_s public.route_subscriptions%rowtype; v_pl public.route_plans%rowtype; v_company uuid;
  v_out public.trips%rowtype; v_ret public.trips%rowtype; v_back uuid; v_day date; v_cust uuid;
  v_group uuid := null; v_oid uuid; v_rid uuid; v_oref text; v_rref text; v_attempt int := 0; v_bags integer := coalesce(p_bags, 0);
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if v_bags < 0 or v_bags > 50 then raise exception 'invalid bags' using errcode = '22023'; end if;
  perform app_private.rate_limit_hit('booking.create');
  perform app_private.consume_captcha_pass('booking');
  select * into v_s from public.route_subscriptions s where s.id = p_subscription_id and s.user_id = v_uid and s.status = 'active' for update;
  if not found then raise exception 'subscription not found' using errcode = 'P0002'; end if;
  if not exists (select 1 from public.profiles p where p.id = v_uid and p.is_active) then raise exception 'account disabled' using errcode = '42501'; end if;
  v_company := v_s.company_id;
  select * into v_pl from public.route_plans pl where pl.company_id = v_company and pl.id = v_s.plan_id;
  select r.return_route_id into v_back from public.routes r where r.company_id = v_company and r.id = v_pl.route_id;

  -- both trips locked in id order (same order as every other two-trip operation)
  perform 1 from public.trips t where t.company_id = v_company and t.id in (p_outbound_trip_id, coalesce(p_return_trip_id, p_outbound_trip_id)) order by t.id for update;
  select * into v_out from public.trips t where t.company_id = v_company and t.id = p_outbound_trip_id and t.route_id = v_pl.route_id;
  if v_out.id is null or not app_private.is_trip_public(v_out.id) then raise exception 'trip not found' using errcode = 'P0002'; end if;
  v_day := app_private.company_day(v_company, v_out.departure_at);
  if v_day < v_s.valid_from or v_day > v_s.valid_to then raise exception 'subscription is not valid on that date' using errcode = '23514'; end if;

  if p_return_trip_id is not null then
    select * into v_ret from public.trips t where t.company_id = v_company and t.id = p_return_trip_id and t.route_id = v_back;
    if v_ret.id is null or v_ret.id = v_out.id or not app_private.is_trip_public(v_ret.id)
       or app_private.company_day(v_company, v_ret.departure_at) <> v_day or v_ret.departure_at < v_out.arrival_at then
      raise exception 'return trip not found' using errcode = 'P0002'; end if;
  end if;

  -- one booked seat per direction per day for a subscription
  if exists (select 1 from public.bookings b join public.trips t on t.company_id = b.company_id and t.id = b.trip_id
              where b.subscription_id = v_s.id and b.status <> 'cancelled' and t.route_id = v_out.route_id
                and app_private.company_day(v_company, t.departure_at) = v_day)
     or (p_return_trip_id is not null and exists (select 1 from public.bookings b join public.trips t on t.company_id = b.company_id and t.id = b.trip_id
              where b.subscription_id = v_s.id and b.status <> 'cancelled' and t.route_id = v_ret.route_id
                and app_private.company_day(v_company, t.departure_at) = v_day)) then
    raise exception 'already booked for this day' using errcode = '23505'; end if;

  if v_out.capacity - v_out.seats_booked < 1 or (p_return_trip_id is not null and v_ret.capacity - v_ret.seats_booked < 1) then
    raise exception 'not enough seats available' using errcode = '23514'; end if;
  if p_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_pickup_stop_id and s.company_id = v_company
       and s.route_id = v_out.route_id and s.is_active and s.stop_type in ('pickup', 'both')) then
    raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_dropoff_stop_id and s.company_id = v_company
       and s.route_id = v_out.route_id and s.is_active and s.stop_type in ('dropoff', 'both')) then
    raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;
  if p_return_trip_id is not null then
    if p_return_pickup_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_return_pickup_stop_id and s.company_id = v_company
         and s.route_id = v_ret.route_id and s.is_active and s.stop_type in ('pickup', 'both')) then
      raise exception 'pickup stop does not belong to the trip route' using errcode = '23514'; end if;
    if p_return_dropoff_stop_id is not null and not exists (select 1 from public.route_stops s where s.id = p_return_dropoff_stop_id and s.company_id = v_company
         and s.route_id = v_ret.route_id and s.is_active and s.stop_type in ('dropoff', 'both')) then
      raise exception 'dropoff stop does not belong to the trip route' using errcode = '23514'; end if;
    v_group := gen_random_uuid();
  end if;

  select c.id into v_cust from public.customers c where c.company_id = v_company and c.user_id = v_uid and c.deleted_at is null;
  if v_cust is null then
    if exists (select 1 from public.customers c where c.company_id = v_company and c.phone = v_s.member_phone and c.deleted_at is null) then
      raise exception 'phone already registered for this company: verify your phone to link it' using errcode = '23505'; end if;
    insert into public.customers (company_id, user_id, full_name, phone) values (v_company, v_uid, v_s.member_name, v_s.member_phone) returning id into v_cust;
  end if;

  loop
    v_attempt := v_attempt + 1;
    v_oref := app_private.new_booking_reference(); v_rref := app_private.new_booking_reference();
    begin
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count, unit_price, total_amount,
                                   currency, status, payment_status, source, created_by, round_trip_group_id, trip_leg, subscription_id, bags_count)
      values (v_company, v_oref, v_out.id, v_cust, p_pickup_stop_id, p_dropoff_stop_id, 1, 0, 0, v_s.currency, 'confirmed', 'paid', 'web', v_uid,
              v_group, case when v_group is null then null else 'outbound' end, v_s.id, v_bags) returning id into v_oid;
      if p_return_trip_id is not null then
        insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count, unit_price, total_amount,
                                     currency, status, payment_status, source, created_by, round_trip_group_id, trip_leg, subscription_id, bags_count)
        values (v_company, v_rref, v_ret.id, v_cust, p_return_pickup_stop_id, p_return_dropoff_stop_id, 1, 0, 0, v_s.currency, 'confirmed', 'paid', 'web', v_uid,
                v_group, 'return', v_s.id, v_bags) returning id into v_rid;
      end if;
      exit;
    exception when unique_violation then
      if v_attempt >= 8 then raise; end if;
    end;
  end loop;

  perform app_private.write_audit('customer', v_company, 'booking.created', 'booking', v_oid,
    jsonb_build_object('trip_id', v_out.id, 'seats', 1, 'bags', v_bags, 'reference', v_oref, 'source', 'web', 'subscription_id', v_s.id, 'leg', 'outbound'));
  if v_rid is not null then
    perform app_private.write_audit('customer', v_company, 'booking.created', 'booking', v_rid,
      jsonb_build_object('trip_id', v_ret.id, 'seats', 1, 'bags', v_bags, 'reference', v_rref, 'source', 'web', 'subscription_id', v_s.id, 'leg', 'return'));
  end if;
  return jsonb_build_object('group_id', v_group,
    'outbound', jsonb_build_object('id', v_oid, 'reference', v_oref, 'trip_id', v_out.id),
    'return', case when v_rid is null then null else jsonb_build_object('id', v_rid, 'reference', v_rref, 'trip_id', v_ret.id) end);
end $function$;
revoke all on function public.create_my_subscriber_booking(uuid, uuid, uuid, uuid, uuid, uuid, uuid, integer) from public, anon;
grant execute on function public.create_my_subscriber_booking(uuid, uuid, uuid, uuid, uuid, uuid, uuid, integer) to authenticated;
