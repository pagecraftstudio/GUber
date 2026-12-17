-- 0119: bags, follow-up C. Staff create_booking takes a bag count (p_bags, default 0). Same rules as the customer path: the 0113 trigger enforces
--   "bags blocked when the trip has no bag capacity", per-passenger limit and trip capacity (staff are NOT exempt). Live definition copied with 3 changes:
--   (1) new last parameter p_bags, validated 0..50; (2) a replay with a different bag count counts as a different request; (3) bags_count is stored.
-- The old 12-argument signature is dropped (a defaulted extra parameter would leave two overloads and make calls ambiguous).
-- ROLLBACK: restore the 12-argument function from 0010 (live copy), drop the 13-argument one.
set search_path = public, extensions;

drop function public.create_booking(uuid, text, text, integer, text, text, text, uuid, uuid, text, text, text);
create function public.create_booking(p_trip_id uuid, p_customer_name text, p_customer_phone text, p_seats integer, p_customer_email text DEFAULT NULL::text, p_university text DEFAULT NULL::text, p_student_id text DEFAULT NULL::text, p_pickup_stop_id uuid DEFAULT NULL::uuid, p_dropoff_stop_id uuid DEFAULT NULL::uuid, p_idempotency_key text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_status text DEFAULT 'confirmed'::text, p_bags integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := auth.uid();
  v_company uuid; v_trip public.trips%rowtype; v_set public.company_settings%rowtype;
  v_name text := trim(coalesce(p_customer_name, ''));
  v_phone text := app_private.normalize_phone(p_customer_phone);
  v_email text := nullif(lower(trim(coalesce(p_customer_email, ''))), '');
  v_key text := nullif(trim(coalesce(p_idempotency_key, '')), '');
  v_bags integer := coalesce(p_bags, 0);
  v_existing public.bookings%rowtype; v_cust uuid; v_id uuid; v_ref text; v_attempt int := 0;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '42501'; end if;

  select t.company_id into v_company from public.trips t where t.id = p_trip_id;
  if v_company is null or not app_private.has_permission(v_company, 'bookings.write') then
    raise exception 'trip not found' using errcode = 'P0002';
  end if;

  if length(v_name) < 1 or length(v_name) > 120 then raise exception 'invalid customer name' using errcode = '22023'; end if;
  if v_phone is null then raise exception 'invalid phone number: must be international format (E.164)' using errcode = '22023'; end if;
  if v_email is not null and (v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(v_email) > 254) then
    raise exception 'invalid email' using errcode = '22023'; end if;
  if p_seats is null or p_seats < 1 then raise exception 'invalid seats' using errcode = '22023'; end if;
  if v_bags < 0 or v_bags > 50 then raise exception 'invalid bags' using errcode = '22023'; end if;
  if p_status not in ('pending', 'confirmed') then raise exception 'invalid initial status' using errcode = '22023'; end if;
  if v_key is not null and length(v_key) > 128 then raise exception 'invalid idempotency key' using errcode = '22023'; end if;
  if length(coalesce(p_notes, '')) > 1000 or length(coalesce(p_university, '')) > 200 or length(coalesce(p_student_id, '')) > 100 then
    raise exception 'input too long' using errcode = '22023'; end if;

  -- retry of an already-completed request? (cheap check before taking the trip lock)
  if v_key is not null then
    select * into v_existing from public.bookings b where b.company_id = v_company and b.idempotency_key = v_key;
    if found then
      if v_existing.trip_id <> p_trip_id or v_existing.seats_count <> p_seats or v_existing.bags_count <> v_bags
         or not exists (select 1 from public.customers c where c.id = v_existing.customer_id and c.phone = v_phone) then
        raise exception 'idempotency key reused with a different request' using errcode = '23505';
      end if;
      return jsonb_build_object('id', v_existing.id, 'reference', v_existing.reference, 'status', v_existing.status,
        'trip_id', v_existing.trip_id, 'customer_id', v_existing.customer_id, 'seats_count', v_existing.seats_count,
        'unit_price', v_existing.unit_price, 'total_amount', v_existing.total_amount, 'currency', v_existing.currency,
        'idempotent_replay', true);
    end if;
  end if;

  -- serialise everybody who touches this trip's seats. Concurrent bookings queue here.
  select * into v_trip from public.trips t where t.id = p_trip_id and t.company_id = v_company for update;
  if not found then raise exception 'trip not found' using errcode = 'P0002'; end if;

  -- same key may have committed while we waited for the lock
  if v_key is not null then
    select * into v_existing from public.bookings b where b.company_id = v_company and b.idempotency_key = v_key;
    if found then
      if v_existing.trip_id <> p_trip_id or v_existing.seats_count <> p_seats or v_existing.bags_count <> v_bags then
        raise exception 'idempotency key reused with a different request' using errcode = '23505'; end if;
      return jsonb_build_object('id', v_existing.id, 'reference', v_existing.reference, 'status', v_existing.status,
        'trip_id', v_existing.trip_id, 'customer_id', v_existing.customer_id, 'seats_count', v_existing.seats_count,
        'unit_price', v_existing.unit_price, 'total_amount', v_existing.total_amount, 'currency', v_existing.currency,
        'idempotent_replay', true);
    end if;
  end if;

  select * into v_set from public.company_settings s where s.company_id = v_company;
  if v_trip.status <> 'scheduled' then raise exception 'trip is not open for booking' using errcode = '23514'; end if;
  if v_trip.departure_at <= now() then raise exception 'trip already departed' using errcode = '23514'; end if;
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

  -- customer: find or create by (company, phone). An existing customer's NAME is never overwritten (risk R4);
  -- only empty optional fields are filled in.
  insert into public.customers (company_id, full_name, phone, email, university, student_id)
  values (v_company, v_name, v_phone, v_email, nullif(trim(coalesce(p_university, '')), ''), nullif(trim(coalesce(p_student_id, '')), ''))
  on conflict (company_id, phone) where deleted_at is null do nothing
  returning id into v_cust;
  if v_cust is null then
    select c.id into v_cust from public.customers c where c.company_id = v_company and c.phone = v_phone and c.deleted_at is null;
    update public.customers c set email = coalesce(c.email, v_email),
           university = coalesce(c.university, nullif(trim(coalesce(p_university, '')), '')),
           student_id = coalesce(c.student_id, nullif(trim(coalesce(p_student_id, '')), ''))
     where c.id = v_cust and ((c.email is null and v_email is not null) or (c.university is null and p_university is not null and trim(p_university) <> '')
                           or (c.student_id is null and p_student_id is not null and trim(p_student_id) <> ''));
  end if;

  loop
    v_attempt := v_attempt + 1;
    v_ref := app_private.new_booking_reference();
    begin
      insert into public.bookings (company_id, reference, trip_id, customer_id, pickup_stop_id, dropoff_stop_id, seats_count,
                                   unit_price, total_amount, currency, status, payment_status, source, idempotency_key, notes, created_by, bags_count)
      values (v_company, v_ref, p_trip_id, v_cust, p_pickup_stop_id, p_dropoff_stop_id, p_seats,
              v_trip.price, v_trip.price * p_seats, v_set.currency, p_status, 'unpaid', 'staff', v_key,
              nullif(trim(coalesce(p_notes, '')), ''), v_uid, v_bags)
      returning id into v_id;
      exit;
    exception when unique_violation then
      if sqlerrm like '%bookings_idempotency_uq%' then
        raise exception 'idempotency key reused with a different request' using errcode = '23505';
      end if;
      if v_attempt >= 8 then raise; end if;      -- reference collision: try another code
    end;
  end loop;

  perform app_private.write_audit('company_user', v_company, 'booking.created', 'booking', v_id,
    jsonb_build_object('trip_id', p_trip_id, 'seats', p_seats, 'bags', v_bags, 'reference', v_ref));
  return jsonb_build_object('id', v_id, 'reference', v_ref, 'status', p_status, 'trip_id', p_trip_id, 'customer_id', v_cust,
    'seats_count', p_seats, 'unit_price', v_trip.price, 'total_amount', v_trip.price * p_seats, 'currency', v_set.currency,
    'idempotent_replay', false);
end $function$;
revoke all on function public.create_booking(uuid, text, text, integer, text, text, text, uuid, uuid, text, text, text, integer) from public, anon;
grant execute on function public.create_booking(uuid, text, text, integer, text, text, text, uuid, uuid, text, text, text, integer) to authenticated;
