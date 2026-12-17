-- 0118: bags, follow-up B. A new bag-only request notifies company staff (in-app inbox), same pattern as shuttle.request_received (0092/0094).
-- WHAT: catalogue row bag.request_received (live, in_app), EN/AR templates (Arabic is a DRAFT for native review), and ONE trigger on bag_shipments
--   (after insert, status 'pending') -> staff with bookings.write get the notice. Recipients come from the row's company, never from the caller.
-- RULES: best effort (any error becomes a WARNING and never rolls back the request); one notice per request per staff user (dedupe key); a suspended
--   company sends nothing; the link is an in-app path.
-- ROLLBACK: drop trigger zz_bag_request_notify on public.bag_shipments; drop function app_private.bag_notify_request();
--   delete from notifications where event_key = 'bag.request_received'; delete from notification_templates where key = 'bag.request_received'; delete from notification_events where key = 'bag.request_received';
set search_path = public, extensions;

insert into notification_events (key, audience, default_channels, mandatory, is_live, description) values
  ('bag.request_received', 'company_staff', array['in_app'], false, true, 'A bag-only request is waiting for a decision');

insert into notification_templates (company_id, key, channel, locale, subject, body) values
  (null, 'bag.request_received', 'in_app', 'en', 'New bag request', '{{bags}} bag(s) from {{from}} to {{to}}. Open bag requests to confirm or reject.'),
  (null, 'bag.request_received', 'in_app', 'ar', 'طلب شنط جديد', '{{bags}} شنطة من {{from}} إلى {{to}}. افتح طلبات الشنط للتأكيد أو الرفض.');

create function app_private.bag_notify_request() returns trigger
language plpgsql security definer set search_path = '' as $$
declare u uuid; v_from text; v_to text;
begin
  if not app_private.company_is_live(new.company_id) then return null; end if;
  begin
    select r.origin_name, r.destination_name into v_from, v_to
      from public.trips t join public.routes r on r.company_id = t.company_id and r.id = t.route_id
     where t.company_id = new.company_id and t.id = new.trip_id;
    for u in select app_private.company_staff_with(new.company_id, 'bookings.write') loop
      perform app_private.enqueue_notification('bag.request_received', u, new.company_id,
        jsonb_build_object('bags', new.bags_count, 'from', v_from, 'to', v_to), 'bag_shipment', new.id,
        'bag.request_received:' || new.id || ':' || u, '/dashboard/bag-shipments');
    end loop;
  exception when others then
    raise warning 'bag request notice failed: % %', sqlstate, sqlerrm;
  end;
  return null;
end $$;
revoke all on function app_private.bag_notify_request() from public, anon, authenticated;
create trigger zz_bag_request_notify after insert on public.bag_shipments for each row
  when (new.status = 'pending') execute function app_private.bag_notify_request();
