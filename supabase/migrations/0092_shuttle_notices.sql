-- 0092: Continuous Shuttle S8a - notice catalogue and producers (DB only). Builds on 0053/0056 (notification core) and 0074-0091 (shuttle).
--
-- WHAT THIS ADDS
--   * 9 rows in notification_events, all is_live = false. S8c ships the EN/AR templates and flips is_live; until then enqueue_notification() is a no-op.
--   * ONE trigger on shuttle_events (after insert, filtered by kind in the WHEN clause, so scans and boardings pay nothing) -> app_private.shuttle_notify_event().
--     None of the shuttle RPCs is edited. Recipients come from the row, never from the caller:
--       booking.confirmed / booking.rejected       -> the booking owner (customers.user_id; a walk-in without an account gets nothing)
--       booking.expired, booking.departure_sweep   -> owners of the bookings that ended 'expired' (a no_show in a sweep gets nothing)
--       session.vehicle_replaced                   -> owners of the affected bookings (payload booking_ids)
--       session.driver_replaced                    -> the new and the old driver (drivers.user_id)
--       passengers.alighted / passengers.closed    -> owners of alighted bookings that still owe money (fare_due > collected, never a pass)
--       leg.overdue, session.halted                -> staff with shuttle.operate + the session's current driver
--   * ONE trigger on shuttle_bookings (after insert, status 'requested') -> staff with shuttle.confirm get shuttle.request_received. Intake writes no event, and
--     editing shuttle_request_booking is exactly what this slice avoids.
--   * app_private.expire_shuttle_requests() is REPLACED (a background job, not an RPC): its booking.expired event now carries booking_ids (capped at 200 by the
--     job's own limit). Before this the event held only a count, so nobody could be told. Behaviour is otherwise identical to 0078.
--
-- RULES
--   * Best effort: the trigger catches every error and raises a WARNING. A notice problem must never roll back a boarding, a halt or a confirmation.
--   * Dedupe: booking-level notices key on the booking (one per user per kind, ever); event-level notices key on the event id. A rerun or a replayed RPC adds nothing.
--   * Suspended / cancelled companies: company_is_live() is checked first, so nothing is sent.
--   * Tenant: every lookup is filtered by the event's company_id; ids inside a payload are never trusted on their own.
--   * Links are in-app paths only (/my-bookings/shuttle, /driver/shuttle, /dashboard/shuttle).
--
-- NOT HERE (S8b / S8c): templates and is_live, close/reconcile, screens, email and push.
--
-- ROLLBACK
--   drop trigger zz_shuttle_events_notify on public.shuttle_events; drop trigger zz_shuttle_request_notify on public.shuttle_bookings;
--   drop function app_private.shuttle_notify_event(), app_private.shuttle_notify_request();
--   delete from notifications where event_key like 'shuttle.%'; delete from notification_events where key like 'shuttle.%';   -- preferences go with the catalogue rows (cascade)
--   then re-create app_private.expire_shuttle_requests() from 0078 (event without booking_ids).
-- RUNNER NOTE: no code reads these objects yet; apply any time before S8c.
set search_path = public, extensions;

-- ======================= CATALOGUE (not live until S8c) =======================
insert into notification_events (key, audience, default_channels, mandatory, is_live, description) values
  ('shuttle.request_received',  'company_staff', array['in_app'], false, false, 'A shuttle seat request is waiting for a decision'),
  ('shuttle.booking_confirmed', 'student',       array['in_app'], false, false, 'Your shuttle seat request was confirmed'),
  ('shuttle.booking_rejected',  'student',       array['in_app'], true,  false, 'Your shuttle seat request was rejected'),
  ('shuttle.booking_expired',   'student',       array['in_app'], true,  false, 'Your shuttle seat request expired without an answer'),
  ('shuttle.vehicle_changed',   'student',       array['in_app'], true,  false, 'The bus for your shuttle booking was replaced'),
  ('shuttle.driver_changed',    'driver',        array['in_app'], false, false, 'The driver of a shuttle bus was changed'),
  ('shuttle.payment_due',       'student',       array['in_app'], true,  false, 'You alighted and still owe the fare'),
  ('shuttle.leg_overdue',       'company_staff', array['in_app'], true,  false, 'A shuttle leg is taking much longer than expected'),
  ('shuttle.halted',            'company_staff', array['in_app'], true,  false, 'A shuttle bus was halted on the road');

-- ======================= PRODUCER: shuttle_events =======================
create function app_private.shuttle_notify_event() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r record; u uuid; v_ev text; v_plate text; v_drv_user uuid; v_ids uuid[]; v_old uuid; v_new uuid; v_day public.shuttle_operating_days%rowtype; v_dir text;
begin
  if not app_private.company_is_live(new.company_id) then return null; end if;
  begin
    -- ---------- confirmed / rejected: the booking owner ----------
    if new.kind in ('booking.confirmed', 'booking.rejected') then
      v_ev := 'shuttle.booking_' || substr(new.kind, 9);
      for r in select b.id, c.user_id, b.seats, b.decision_reason, d.stations, ru.direction, b.from_pos, b.to_pos
                 from public.shuttle_bookings b
                 join public.customers c on c.company_id = b.company_id and c.id = b.customer_id
                 join public.shuttle_operating_days d on d.company_id = b.company_id and d.id = b.day_id
                 join public.shuttle_runs ru on ru.company_id = b.company_id and ru.id = b.run_id
                where b.company_id = new.company_id and b.id = (new.payload ->> 'booking_id')::uuid and c.user_id is not null loop
        perform app_private.enqueue_notification(v_ev, r.user_id, new.company_id,
          jsonb_build_object('seats', r.seats, 'from', app_private.shuttle_station_name(r.stations, r.direction, r.from_pos),
                             'to', app_private.shuttle_station_name(r.stations, r.direction, r.to_pos), 'reason', r.decision_reason),
          'shuttle_booking', r.id, v_ev || ':' || r.id, '/my-bookings/shuttle');
      end loop;

    -- ---------- expired (job) and the departure sweep: owners of bookings that ended 'expired' ----------
    elsif new.kind in ('booking.expired', 'booking.departure_sweep') then
      select array_agg(x::uuid) into v_ids from jsonb_array_elements_text(case when jsonb_typeof(new.payload -> 'booking_ids') = 'array' then new.payload -> 'booking_ids' else '[]'::jsonb end) x;
      for r in select b.id, c.user_id, b.seats, d.stations, ru.direction, b.from_pos, b.to_pos
                 from public.shuttle_bookings b
                 join public.customers c on c.company_id = b.company_id and c.id = b.customer_id
                 join public.shuttle_operating_days d on d.company_id = b.company_id and d.id = b.day_id
                 join public.shuttle_runs ru on ru.company_id = b.company_id and ru.id = b.run_id
                where b.company_id = new.company_id and b.id = any (coalesce(v_ids, '{}')) and b.status = 'expired' and c.user_id is not null loop
        perform app_private.enqueue_notification('shuttle.booking_expired', r.user_id, new.company_id,
          jsonb_build_object('seats', r.seats, 'from', app_private.shuttle_station_name(r.stations, r.direction, r.from_pos),
                             'to', app_private.shuttle_station_name(r.stations, r.direction, r.to_pos)),
          'shuttle_booking', r.id, 'shuttle.booking_expired:' || r.id, '/my-bookings/shuttle');
      end loop;

    -- ---------- vehicle replaced: owners of the affected bookings ----------
    elsif new.kind = 'session.vehicle_replaced' then
      select b2.plate_number into v_plate from public.buses b2 where b2.company_id = new.company_id and b2.id = (new.payload -> 'result' ->> 'new_vehicle_id')::uuid;
      select array_agg(x::uuid) into v_ids from jsonb_array_elements_text(case when jsonb_typeof(new.payload -> 'booking_ids') = 'array' then new.payload -> 'booking_ids' else '[]'::jsonb end) x;
      for r in select b.id, c.user_id from public.shuttle_bookings b
                 join public.customers c on c.company_id = b.company_id and c.id = b.customer_id
                where b.company_id = new.company_id and b.id = any (coalesce(v_ids, '{}')) and c.user_id is not null loop
        perform app_private.enqueue_notification('shuttle.vehicle_changed', r.user_id, new.company_id, jsonb_build_object('plate', v_plate),
          'shuttle_booking', r.id, 'shuttle.vehicle_changed:' || new.id || ':' || r.id, '/my-bookings/shuttle');
      end loop;

    -- ---------- driver replaced: the new and the old driver ----------
    elsif new.kind = 'session.driver_replaced' then
      v_old := (new.payload -> 'result' ->> 'old_driver_id')::uuid;
      v_new := (new.payload -> 'result' ->> 'new_driver_id')::uuid;
      select b2.plate_number into v_plate from public.shuttle_vehicle_sessions s join public.buses b2 on b2.company_id = s.company_id and b2.id = s.vehicle_id
       where s.company_id = new.company_id and s.id = new.session_id;
      for r in select d.user_id, d.full_name, (d.id = v_new) as is_new from public.drivers d
                where d.company_id = new.company_id and d.id in (v_old, v_new) and d.user_id is not null loop
        perform app_private.enqueue_notification('shuttle.driver_changed', r.user_id, new.company_id,
          jsonb_build_object('plate', v_plate, 'driver', (select d2.full_name from public.drivers d2 where d2.company_id = new.company_id and d2.id = v_new)),
          'shuttle_session', new.session_id, 'shuttle.driver_changed:' || new.id || ':' || r.user_id, '/driver/shuttle');
      end loop;

    -- ---------- alight: the owner of a booking that alighted and still owes the fare ----------
    -- the event holds counts only, so the alightings of THIS session are read; per-booking dedupe makes earlier ones harmless
    elsif new.kind in ('passengers.alighted', 'passengers.closed') and new.session_id is not null then
      for r in select b.id, c.user_id, bal.balance from public.shuttle_alightings a
                 join public.shuttle_bookings b on b.company_id = a.company_id and b.id = a.booking_id
                 join public.customers c on c.company_id = b.company_id and c.id = b.customer_id
                 cross join lateral app_private.shuttle_balance(b.id) bal
                where a.company_id = new.company_id and a.session_id = new.session_id and b.payment_mode <> 'subscription'
                  and b.fare_due > 0 and bal.balance > 0 and c.user_id is not null loop
        perform app_private.enqueue_notification('shuttle.payment_due', r.user_id, new.company_id, jsonb_build_object('amount', r.balance),
          'shuttle_booking', r.id, 'shuttle.payment_due:' || r.id, '/my-bookings/shuttle');
      end loop;

    -- ---------- overdue leg / halted: staff who operate + the session's driver ----------
    elsif new.kind in ('leg.overdue', 'session.halted') then
      v_ev := case new.kind when 'leg.overdue' then 'shuttle.leg_overdue' else 'shuttle.halted' end;
      select b2.plate_number, d.user_id into v_plate, v_drv_user from public.shuttle_vehicle_sessions s
        join public.buses b2 on b2.company_id = s.company_id and b2.id = s.vehicle_id
        join public.drivers d on d.company_id = s.company_id and d.id = s.current_driver_id
       where s.company_id = new.company_id and s.id = new.session_id;
      for u in select x from (select app_private.company_staff_with(new.company_id, 'shuttle.operate') x
                              union select v_drv_user where v_drv_user is not null) q loop
        perform app_private.enqueue_notification(v_ev, u, new.company_id,
          jsonb_build_object('plate', v_plate, 'minutes', new.payload ->> 'elapsed_minutes', 'reason', new.payload ->> 'reason'),
          'shuttle_session', new.session_id, v_ev || ':' || new.id || ':' || u,
          case when u = v_drv_user then '/driver/shuttle' else '/dashboard/shuttle' end);
      end loop;
    end if;
  exception when others then
    raise warning 'shuttle notice for % failed: % %', new.kind, sqlstate, sqlerrm;
  end;
  return null;
end $$;
revoke all on function app_private.shuttle_notify_event() from public, anon, authenticated;
create trigger zz_shuttle_events_notify after insert on public.shuttle_events for each row
  when (new.kind in ('booking.confirmed', 'booking.rejected', 'booking.expired', 'booking.departure_sweep', 'session.vehicle_replaced', 'session.driver_replaced',
                     'passengers.alighted', 'passengers.closed', 'leg.overdue', 'session.halted'))
  execute function app_private.shuttle_notify_event();

-- ======================= PRODUCER: a new request waits for staff =======================
create function app_private.shuttle_notify_request() returns trigger
language plpgsql security definer set search_path = '' as $$
declare u uuid; v_name text;
begin
  if not app_private.company_is_live(new.company_id) then return null; end if;
  begin
    select c.full_name into v_name from public.customers c where c.company_id = new.company_id and c.id = new.customer_id;
    for u in select app_private.company_staff_with(new.company_id, 'shuttle.confirm') loop
      perform app_private.enqueue_notification('shuttle.request_received', u, new.company_id,
        jsonb_build_object('name', v_name, 'seats', new.seats), 'shuttle_booking', new.id, 'shuttle.request_received:' || new.id || ':' || u, '/dashboard/shuttle');
    end loop;
  exception when others then
    raise warning 'shuttle request notice failed: % %', sqlstate, sqlerrm;
  end;
  return null;
end $$;
revoke all on function app_private.shuttle_notify_request() from public, anon, authenticated;
create trigger zz_shuttle_request_notify after insert on public.shuttle_bookings for each row
  when (new.status = 'requested') execute function app_private.shuttle_notify_request();

-- ======================= expire_shuttle_requests: the event now names the bookings (0078 body otherwise) =======================
create or replace function app_private.expire_shuttle_requests() returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; v_n integer := 0; v_k integer; v_ids uuid[];
begin
  for r in select distinct b.run_id, b.company_id, b.day_id
             from public.shuttle_bookings b
             join public.shuttle_runs ru on ru.company_id = b.company_id and ru.id = b.run_id
             join public.shuttle_operating_days d on d.company_id = b.company_id and d.id = b.day_id
            where b.status = 'requested'
              and (coalesce(b.expires_at, b.requested_at + make_interval(mins => coalesce((d.config ->> 'request_ttl_minutes')::integer, 20))) < now()
                   or ru.status not in ('planned', 'active') or d.status <> 'open')
            order by b.run_id limit 200 loop
    perform 1 from public.shuttle_runs x where x.id = r.run_id for update;                       -- run first, like every writer
    with u as (
      update public.shuttle_bookings b set status = 'expired'
       from public.shuttle_runs ru, public.shuttle_operating_days d
       where b.run_id = r.run_id and b.status = 'requested' and ru.id = b.run_id and d.id = b.day_id
         and (coalesce(b.expires_at, b.requested_at + make_interval(mins => coalesce((d.config ->> 'request_ttl_minutes')::integer, 20))) < now()
              or ru.status not in ('planned', 'active') or d.status <> 'open')
       returning b.id)
    select coalesce(array_agg(u.id), '{}'), count(*) into v_ids, v_k from u;
    if v_k > 0 then
      insert into public.shuttle_events (company_id, day_id, session_id, kind, actor_id, actor_role, payload)
      values (r.company_id, r.day_id, null, 'booking.expired', null, 'system', jsonb_build_object('run_id', r.run_id, 'count', v_k, 'booking_ids', to_jsonb(v_ids)));
      v_n := v_n + v_k;
    end if;
  end loop;
  return v_n;
end $$;
