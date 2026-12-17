-- 0116: bags, Phase 4 (bag-only requests by customers). Requires 0113-0115.
-- WHAT: create_my_bag_shipment (a signed-in customer asks to send bags on a trip, no seat), my_bag_shipments (own requests), cancel_my_bag_shipment
--   (own, only while pending). Same rules as booking: company comes from the trip, the customer is the caller's own row (never attaches a
--   pre-existing phone row), rate limit + captcha pass, idempotency key. Price = bags x the trip's bag_only_price, computed here, never sent by the client.
--   The company then confirms or rejects (0114). Bag space is held while pending (0113 counts pending + confirmed).
-- RULES here (the capacity and "bag-only offered" rules stay in the 0113 trigger): trip public, 1..50 bags, E.164 phones, pickup and drop-off are
--   active stops of the trip's route, pickup before drop-off.
-- LIMIT: a retry with the same key returns the first request even if the details differ (the form makes one key per attempt).
-- ROLLBACK: drop the three functions; drop index bag_shipments_key_uq; alter table bag_shipments drop column idempotency_key;
set search_path = public, extensions;

alter table bag_shipments add column idempotency_key text check (length(idempotency_key) between 1 and 128);
create unique index bag_shipments_key_uq on bag_shipments (company_id, idempotency_key) where idempotency_key is not null;

create function public.create_my_bag_shipment(p_trip_id uuid, p_bags integer, p_sender_name text, p_sender_phone text, p_receiver_name text, p_receiver_phone text,
  p_pickup_stop_id uuid, p_dropoff_stop_id uuid, p_idempotency_key text default null, p_notes text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid(); v_company uuid; v_trip public.trips%rowtype; v_cur char(3);
  v_sname text := trim(coalesce(p_sender_name, '')); v_sphone text := app_private.normalize_phone(p_sender_phone);
  v_rname text := trim(coalesce(p_receiver_name, '')); v_rphone text := app_private.normalize_phone(p_receiver_phone);
  v_key text := nullif(trim(coalesce(p_idempotency_key, '')), ''); v_notes text := nullif(trim(coalesce(p_notes, '')), '');
  v_pick public.route_stops%rowtype; v_drop public.route_stops%rowtype; v_cust uuid; v_row public.bag_shipments%rowtype;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if not exists (select 1 from public.profiles p where p.id = v_uid and p.is_active) then raise exception 'account disabled' using errcode = '42501'; end if;
  perform app_private.rate_limit_hit('booking.create');

  select t.company_id into v_company from public.trips t where t.id = p_trip_id;
  if v_company is null or not app_private.is_trip_public(p_trip_id) then raise exception 'trip not found' using errcode = 'P0002'; end if;

  if v_key is not null then
    if length(v_key) > 128 then raise exception 'invalid idempotency key' using errcode = '22023'; end if;
    perform pg_advisory_xact_lock(hashtextextended(v_company::text || ':bag:' || v_key, 0));
    select s.* into v_row from public.bag_shipments s where s.company_id = v_company and s.idempotency_key = v_key and s.customer_id in (select app_private.my_customer_ids());
    if found then
      return jsonb_build_object('id', v_row.id, 'reference', v_row.reference, 'status', v_row.status, 'bags_count', v_row.bags_count,
                                'total_amount', v_row.total_amount, 'currency', v_row.currency, 'idempotent_replay', true);
    end if;
  end if;
  perform app_private.consume_captcha_pass('booking');

  if length(v_sname) not between 1 and 120 or length(v_rname) not between 1 and 120 then raise exception 'invalid name' using errcode = '22023'; end if;
  if v_sphone is null or v_rphone is null then raise exception 'invalid phone number: must be international format (E.164)' using errcode = '22023'; end if;
  if p_bags is null or p_bags < 1 or p_bags > 50 then raise exception 'invalid bags' using errcode = '22023'; end if;
  if length(coalesce(p_notes, '')) > 1000 then raise exception 'input too long' using errcode = '22023'; end if;

  select * into v_trip from public.trips t where t.id = p_trip_id and t.company_id = v_company for update;
  if not found or not app_private.is_trip_public(p_trip_id) then raise exception 'trip not found' using errcode = 'P0002'; end if;
  if not v_trip.bag_only_enabled or v_trip.bag_only_price is null then raise exception 'bag-only transport is not offered on this trip' using errcode = 'P0001'; end if;

  select * into v_pick from public.route_stops s where s.id = p_pickup_stop_id and s.company_id = v_company and s.route_id = v_trip.route_id and s.is_active and s.stop_type in ('pickup','both');
  select * into v_drop from public.route_stops s where s.id = p_dropoff_stop_id and s.company_id = v_company and s.route_id = v_trip.route_id and s.is_active and s.stop_type in ('dropoff','both');
  if v_pick.id is null or v_drop.id is null or v_pick.stop_order >= v_drop.stop_order then
    raise exception 'pickup and drop-off must be stops of this trip, pickup first' using errcode = '23514'; end if;

  select c.id into v_cust from public.customers c where c.company_id = v_company and c.user_id = v_uid and c.deleted_at is null;
  if v_cust is null then
    if exists (select 1 from public.customers c where c.company_id = v_company and c.phone = v_sphone and c.deleted_at is null) then
      raise exception 'phone already registered for this company: verify your phone to link it' using errcode = '23505'; end if;
    insert into public.customers (company_id, user_id, full_name, phone) values (v_company, v_uid, v_sname, v_sphone) returning id into v_cust;
  end if;

  select s.currency into v_cur from public.company_settings s where s.company_id = v_company;
  -- shortcut: no retry on a reference collision (8 random hex characters per company), upgrade if it ever shows in logs
  insert into public.bag_shipments (company_id, trip_id, customer_id, bags_count, unit_price, total_amount, currency, sender_name, sender_phone, receiver_name, receiver_phone,
                                    pickup_stop_id, dropoff_stop_id, notes, idempotency_key)
  values (v_company, p_trip_id, v_cust, p_bags, v_trip.bag_only_price, v_trip.bag_only_price * p_bags, v_cur, v_sname, v_sphone, v_rname, v_rphone,
          v_pick.id, v_drop.id, v_notes, v_key)
  returning * into v_row;
  perform app_private.write_audit('customer', v_company, 'bag_shipment.created', 'bag_shipment', v_row.id, jsonb_build_object('trip_id', p_trip_id, 'bags', p_bags, 'reference', v_row.reference));
  return jsonb_build_object('id', v_row.id, 'reference', v_row.reference, 'status', v_row.status, 'bags_count', v_row.bags_count,
                            'total_amount', v_row.total_amount, 'currency', v_row.currency, 'idempotent_replay', false);
end $$;
revoke all on function public.create_my_bag_shipment(uuid, integer, text, text, text, text, uuid, uuid, text, text) from public, anon;
grant execute on function public.create_my_bag_shipment(uuid, integer, text, text, text, text, uuid, uuid, text, text) to authenticated;

create function public.my_bag_shipments() returns table (id uuid, company_id uuid, company_name text, reference text, trip_id uuid, origin_name text, destination_name text,
  departure_at timestamptz, bags_count smallint, total_amount numeric, currency char(3), status text, receiver_name text, pickup_name text, dropoff_name text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select s.id, s.company_id, co.name, s.reference, s.trip_id, r.origin_name, r.destination_name, t.departure_at, s.bags_count, s.total_amount, s.currency, s.status,
         s.receiver_name, p.name, d.name, s.created_at
  from public.bag_shipments s
  join public.companies co on co.id = s.company_id
  join public.trips t on t.company_id = s.company_id and t.id = s.trip_id
  join public.routes r on r.company_id = s.company_id and r.id = t.route_id
  join public.route_stops p on p.company_id = s.company_id and p.id = s.pickup_stop_id
  join public.route_stops d on d.company_id = s.company_id and d.id = s.dropoff_stop_id
  where s.customer_id in (select app_private.my_customer_ids())
  order by s.created_at desc
  limit 100
$$;
revoke all on function public.my_bag_shipments() from public, anon;
grant execute on function public.my_bag_shipments() to authenticated;

create function public.cancel_my_bag_shipment(p_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  select id, status into s from public.bag_shipments where id = p_id and customer_id in (select app_private.my_customer_ids()) for update;
  if not found then raise exception 'shipment not found' using errcode = 'P0002'; end if;   -- same answer for someone else's id
  if s.status <> 'pending' then raise exception 'only a pending request can be cancelled; contact the company' using errcode = 'P0001'; end if;
  update public.bag_shipments set status = 'cancelled' where id = p_id;
  return 'cancelled';
end $$;
revoke all on function public.cancel_my_bag_shipment(uuid) from public, anon;
grant execute on function public.cancel_my_bag_shipment(uuid) to authenticated;
