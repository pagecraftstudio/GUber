-- 0117: bags, follow-up A. Show bookings.bags_count on the two booking read models. Read-only: no new data, no new access.
-- WHAT: booking_list (staff view) and my_booking_details (customer RPC) gain a bags_count column, appended last.
-- ROLLBACK: recreate booking_list from 0035 (drop view first, a view cannot lose a column); recreate my_booking_details from 0013 (drop function first).
set search_path = public, extensions;

create or replace view public.booking_list with (security_invoker = true) as
select b.id, b.company_id, b.reference, b.trip_id, b.customer_id, b.seats_count, b.unit_price, b.total_amount, b.amount_paid,
       b.currency, b.status, b.payment_status, b.source, b.notes, b.created_at,
       t.departure_at as trip_departure_at, t.status as trip_status, t.route_id, r.name as route_name,
       c.full_name as customer_name, c.phone as customer_phone, c.email::text as customer_email,
       c.student_id as customer_student_id, c.university as customer_university,
       coalesce(k.total, 0)::int as tickets_total, coalesce(k.boarded, 0)::int as tickets_boarded,
       case when coalesce(k.total, 0) = 0 or coalesce(k.boarded, 0) = 0 then 'not_boarded'
            when k.boarded >= k.total then 'boarded'
            else 'partial' end as boarding_status,
       (b.subscription_id is not null) as is_subscriber,
       b.bags_count
  from public.bookings b
  left join public.trips t     on t.company_id = b.company_id and t.id = b.trip_id
  left join public.routes r    on r.company_id = t.company_id and r.id = t.route_id
  left join public.customers c on c.company_id = b.company_id and c.id = b.customer_id
  left join lateral (
    select count(*) filter (where tk.status <> 'void') as total, count(*) filter (where tk.status = 'boarded') as boarded
      from public.tickets tk where tk.company_id = b.company_id and tk.booking_id = b.id
  ) k on true;

drop function public.my_booking_details(uuid);
create function public.my_booking_details(p_company_id uuid default null)
returns table (
  id uuid, company_id uuid, company_name text, company_slug text, reference text, trip_id uuid,
  seats_count smallint, total_amount numeric, currency char(3), status text, payment_status text,
  created_at timestamptz, cancelled_at timestamptz,
  origin_name text, destination_name text, departure_at timestamptz, arrival_at timestamptz, trip_status text,
  pickup_stop_name text, dropoff_stop_name text, can_cancel boolean, bags_count smallint)
language sql stable security definer set search_path = '' as $$
  select b.id, b.company_id, c.name, c.slug::text, b.reference, b.trip_id,
         b.seats_count, b.total_amount, b.currency, b.status, b.payment_status, b.created_at, b.cancelled_at,
         r.origin_name, r.destination_name, t.departure_at, t.arrival_at, t.status,
         ps.name, ds.name,
         (b.status in ('pending', 'confirmed') and t.status = 'scheduled'
          and t.departure_at - now() >= make_interval(hours => s.cancellation_window_hours)),
         b.bags_count
  from public.bookings b
  join public.companies c        on c.id = b.company_id
  join public.company_settings s on s.company_id = b.company_id
  join public.trips t            on t.company_id = b.company_id and t.id = b.trip_id
  join public.routes r           on r.company_id = t.company_id and r.id = t.route_id
  left join public.route_stops ps on ps.company_id = b.company_id and ps.id = b.pickup_stop_id
  left join public.route_stops ds on ds.company_id = b.company_id and ds.id = b.dropoff_stop_id
  where b.customer_id in (select app_private.my_customer_ids())
    and (p_company_id is null or b.company_id = p_company_id)
  order by b.created_at desc
$$;
revoke all on function public.my_booking_details(uuid) from public, anon;
grant execute on function public.my_booking_details(uuid) to authenticated;
