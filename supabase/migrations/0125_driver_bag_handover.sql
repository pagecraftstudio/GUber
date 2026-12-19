-- 0125: bags, driver handover. The assigned driver sees the confirmed bag-only requests of THEIR trip and confirms "took the bags" at pickup and
-- "delivered" at the drop-off. Company staff and the sender get a notice for each step.
-- WHAT: bag_shipments.picked_up_at/picked_up_by/delivered_by (written only by driver_mark_bags; clients have select only);
--   driver_trip_bags(trip) (assigned driver only: reference, bag count, sender/receiver names + phones, stops, status; phones only until delivery);
--   driver_mark_bags(trip, shipment, 'picked_up'|'delivered') (idempotent repeat, picked_up first, trip not cancelled/completed for pickup);
--   rate-limit buckets; 3 notification events + EN/AR templates (Arabic is a DRAFT for native review).
-- PRIVACY: unlike the passenger manifest (no phones), bag requests show sender/receiver phones to the assigned driver, by decision of the owner, so the
--   driver can reach the people at the stops. Never other drivers' trips, never pending/rejected/cancelled requests.
-- ROLLBACK: drop function public.driver_trip_bags(uuid), public.driver_mark_bags(uuid, uuid, text);
--   delete from notifications where event_key in ('bag.picked_up','bag.delivered','bag.driver_update'); delete from notification_templates where key in (same);
--   delete from notification_events where key in (same); delete from app_private.rate_limit_policies where bucket in ('driver.bags','driver.bag_mark');
--   alter table public.bag_shipments drop column picked_up_at, drop column picked_up_by, drop column delivered_by;
set search_path = public, extensions;

alter table public.bag_shipments
  add column picked_up_at timestamptz,
  add column picked_up_by uuid,
  add column delivered_by uuid,
  add constraint bag_shipments_picked_up_by_fk foreign key (company_id, picked_up_by) references public.drivers(company_id, id) on delete restrict,
  add constraint bag_shipments_delivered_by_fk foreign key (company_id, delivered_by) references public.drivers(company_id, id) on delete restrict,
  add constraint bag_shipments_pickup_state check (picked_up_at is null or status in ('confirmed', 'delivered', 'cancelled'));

insert into app_private.rate_limit_policies (bucket, window_seconds, max_hits, description) values
  ('driver.bags', 60, 60, 'driver_trip_bags per driver per minute (screen opens and refreshes)'),
  ('driver.bag_mark', 60, 30, 'driver_mark_bags per driver per minute');

insert into notification_events (key, audience, default_channels, mandatory, is_live, description) values
  ('bag.picked_up',     'student',       array['in_app'], false, true, 'The driver took your bags'),
  ('bag.delivered',     'student',       array['in_app'], false, true, 'Your bags were delivered'),
  ('bag.driver_update', 'company_staff', array['in_app'], false, true, 'A driver took or delivered a bag request');
insert into notification_templates (company_id, key, channel, locale, subject, body) values
  (null, 'bag.picked_up', 'in_app', 'en', 'Your bags are on the way', 'The driver took your {{bags}} bag(s) ({{ref}}).'),
  (null, 'bag.picked_up', 'in_app', 'ar', 'شنطك في الطريق', 'السواق استلم {{bags}} شنطة بتاعتك ({{ref}}).'),
  (null, 'bag.delivered', 'in_app', 'en', 'Your bags were delivered', 'Your {{bags}} bag(s) ({{ref}}) were delivered.'),
  (null, 'bag.delivered', 'in_app', 'ar', 'الشنط اتسلمت', '{{bags}} شنطة بتاعتك ({{ref}}) اتسلمت.'),
  (null, 'bag.driver_update', 'in_app', 'en', 'Bag request update', 'The driver {{step}} {{bags}} bag(s) ({{ref}}).'),
  (null, 'bag.driver_update', 'in_app', 'ar', 'تحديث طلب شنط', 'السواق {{step}} {{bags}} شنطة ({{ref}}).');

create function public.driver_trip_bags(p_trip_id uuid)
returns table (id uuid, reference text, bags_count smallint, sender_name text, sender_phone text, receiver_name text, receiver_phone text,
               pickup_stop text, dropoff_stop text, status text, picked_up_at timestamptz)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare t public.trips%rowtype;
begin
  perform app_private.rate_limit_hit('driver.bags');
  t := app_private.driver_trip(p_trip_id);   -- 28000 not signed in / P0002 not YOUR trip
  return query
    select s.id, s.reference, s.bags_count, s.sender_name,
           case when s.status = 'confirmed' then s.sender_phone end, s.receiver_name,
           case when s.status = 'confirmed' then s.receiver_phone end,
           ps.name, ds.name, s.status, s.picked_up_at
      from public.bag_shipments s
      left join public.route_stops ps on ps.company_id = s.company_id and ps.id = s.pickup_stop_id
      left join public.route_stops ds on ds.company_id = s.company_id and ds.id = s.dropoff_stop_id
     where s.company_id = t.company_id and s.trip_id = t.id and s.status in ('confirmed', 'delivered')
     order by (s.status = 'delivered'), ps.stop_order nulls last, s.reference;
end $$;
revoke all on function public.driver_trip_bags(uuid) from public, anon;
grant execute on function public.driver_trip_bags(uuid) to authenticated;

create function public.driver_mark_bags(p_trip_id uuid, p_shipment_id uuid, p_action text)
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t public.trips%rowtype; s public.bag_shipments%rowtype; v_cust uuid; v_ev text; v_step text; u uuid; changed boolean := true;
begin
  perform app_private.rate_limit_hit('driver.bag_mark');
  if p_action not in ('picked_up', 'delivered') then raise exception 'invalid bag action' using errcode = '22023'; end if;
  t := app_private.driver_trip(p_trip_id, true);
  select * into s from public.bag_shipments x where x.id = p_shipment_id and x.trip_id = t.id and x.company_id = t.company_id for update;
  if not found or s.status not in ('confirmed', 'delivered') then raise exception 'bag request not found' using errcode = 'P0002'; end if;

  if p_action = 'picked_up' then
    if s.picked_up_at is not null then changed := false;                                   -- repeat tap
    elsif s.status <> 'confirmed' then raise exception 'bag request not found' using errcode = 'P0002';
    elsif t.status in ('completed', 'cancelled') then raise exception 'trip is over' using errcode = '23514';
    else update public.bag_shipments set picked_up_at = now(), picked_up_by = t.driver_id where id = s.id; end if;
  else
    if s.status = 'delivered' then changed := false;
    elsif s.picked_up_at is null then raise exception 'bags not picked up yet' using errcode = '23514';
    elsif t.status = 'cancelled' then raise exception 'trip is over' using errcode = '23514';
    else update public.bag_shipments set status = 'delivered', delivered_by = t.driver_id where id = s.id; end if;
  end if;

  if changed then
    perform app_private.write_audit('company_user', t.company_id, 'bag_shipment.' || p_action, 'bag_shipment', s.id, jsonb_build_object('trip_id', t.id, 'by', 'driver'));
    begin   -- best effort: a notice failure never undoes the handover
      v_step := case p_action when 'picked_up' then 'took' else 'delivered' end;
      v_ev := case p_action when 'picked_up' then 'bag.picked_up' else 'bag.delivered' end;
      select c.user_id into v_cust from public.customers c where c.company_id = s.company_id and c.id = s.customer_id;
      if v_cust is not null then
        perform app_private.enqueue_notification(v_ev, v_cust, s.company_id, jsonb_build_object('bags', s.bags_count, 'ref', s.reference),
          'bag_shipment', s.id, v_ev || ':' || s.id || ':' || v_cust, '/my-bookings/bags');
      end if;
      for u in select app_private.company_staff_with(s.company_id, 'bookings.write') loop
        perform app_private.enqueue_notification('bag.driver_update', u, s.company_id,
          jsonb_build_object('bags', s.bags_count, 'ref', s.reference, 'step', v_step), 'bag_shipment', s.id,
          'bag.driver_update:' || p_action || ':' || s.id || ':' || u, '/dashboard/bag-shipments');
      end loop;
    exception when others then raise warning 'bag driver notice failed: % %', sqlstate, sqlerrm;
    end;
  end if;
  return jsonb_build_object('shipment_id', s.id, 'action', p_action, 'changed', changed);
end $$;
revoke all on function public.driver_mark_bags(uuid, uuid, text) from public, anon;
grant execute on function public.driver_mark_bags(uuid, uuid, text) to authenticated;
