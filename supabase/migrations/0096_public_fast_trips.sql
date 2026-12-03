-- 0096: "Fast trips" public read. One anonymous RPC, no table, no change to any existing object.
--
-- WHAT IT SHOWS (per live shuttle service): service name, route (origin/destination), lowest fare, a `running` flag, and where each bus is, BY STATION NAME ONLY.
-- WHAT IT NEVER SHOWS: plates, driver names or ids, vehicle/session/booking ids, seat counts, passenger data, out-of-service buses.
--   buses[] = [{state, station, next_station}], state in ready | loading | arrived | in_transit; next_station only while in_transit (the leg's next stop).
--   Order is creation order, with no id in the output, so nothing links a card to a bus.
-- ELIGIBLE = same gate as public_search_trips (0013: company trial/active and not deleted, website published, booking enabled, route active)
--   + service is_active + the company plan grants feature_shuttle_ops (app_private.shuttle_enabled). Anything else is simply absent.
-- running = at least one bus loading / in transit / arrived on today's OPEN day (company time zone). A service with no open day today is listed with no buses.
-- lowest_fare = min over the service's fare matrix (null when no fare is set yet). Currency = company_settings.currency.
-- p_company_id: the company site passes the company id it resolved from its slug (never from the URL); the marketplace passes null (all companies).
-- Limit 50 by default, 100 max, 20 buses per service. Running services first, then company and service name.
--
-- ROLLBACK: drop function public.public_shuttle_services(uuid, integer);
-- RUNNER NOTE: apply before deploying the code that calls it (the code treats any failure as "no cards").
set search_path = public, extensions;

create function public.public_shuttle_services(p_company_id uuid default null, p_limit integer default 50)
returns table (service_id uuid, company_id uuid, company_name text, company_slug text, service_name text, origin_name text, destination_name text,
               lowest_fare numeric, currency char(3), running boolean, buses jsonb)
language sql stable security definer set search_path = '' as $$
  select s.id, c.id, c.name, c.slug::text, s.name, r.origin_name, r.destination_name, f.lowest, cs.currency, coalesce(b.running, false), coalesce(b.buses, '[]'::jsonb)
    from public.shuttle_services s
    join public.companies c on c.id = s.company_id
    join public.company_settings cs on cs.company_id = s.company_id
    join public.website_settings w on w.company_id = s.company_id
    join public.routes r on r.company_id = s.company_id and r.id = s.route_id
    left join lateral (select min(ff.price) as lowest from public.shuttle_fares ff where ff.company_id = s.company_id and ff.service_id = s.id) f on true
    left join lateral (
      select bool_or(x.state in ('loading', 'in_transit', 'arrived')) as running,
             jsonb_agg(jsonb_build_object('state', x.state, 'station', x.station, 'next_station', x.next_station) order by x.created_at, x.id) as buses
        from (select ss.id, ss.created_at, ss.state,
                     app_private.shuttle_station_name(d.stations, rn.direction, ss.station_idx) as station,
                     case when ss.state = 'in_transit' then app_private.shuttle_station_name(d.stations, rn.direction, ss.station_idx + 1) end as next_station
                from public.shuttle_operating_days d
                join public.shuttle_vehicle_sessions ss on ss.company_id = d.company_id and ss.day_id = d.id
                join public.shuttle_runs rn on rn.company_id = ss.company_id and rn.id = ss.current_run_id
               where d.company_id = s.company_id and d.service_id = s.id and d.status = 'open'
                 and d.service_date = (now() at time zone cs.timezone)::date
                 and ss.state in ('ready', 'loading', 'in_transit', 'arrived')
               order by ss.created_at, ss.id limit 20) x
    ) b on true
   where s.is_active and c.deleted_at is null and c.status in ('trial', 'active')
     and cs.booking_enabled and w.is_published and r.is_active and r.deleted_at is null
     and app_private.shuttle_enabled(s.company_id)
     and (p_company_id is null or s.company_id = p_company_id)
   order by coalesce(b.running, false) desc, c.name, s.name, s.id
   limit least(greatest(coalesce(p_limit, 50), 1), 100)
$$;
revoke all on function public.public_shuttle_services(uuid, integer) from public;
grant execute on function public.public_shuttle_services(uuid, integer) to anon, authenticated;
