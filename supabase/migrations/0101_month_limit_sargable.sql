-- 0101: the two monthly plan-limit triggers count with a predicate the index can use.
-- WHY (measured, tests/load/volume-load.sh): bookings_month_limit (0010) and trips_month_limit (0011) counted rows with
--   date_trunc('month', col at time zone tz) = date_trunc('month', ...), which cannot use (company_id, created_at) / (company_id, departure_at).
--   Every insert therefore read the company's WHOLE history while holding the company-wide advisory lock. With 300k bookings one booking cost ~200 ms
--   and all bookings of that company queued behind it: 5.6 bookings/s, p95 10 s. With the range form below: 1,470/s, p95 38 ms, same rows counted.
-- MEANING IS UNCHANGED: "created (or departing) in the same calendar month as now / as the new row, in the company time zone" is exactly
--   col >= first instant of that month in the zone and col < first instant of the next month in the zone (suite 94 proves the two forms agree across month and DST edges).
-- Only the function bodies change (create or replace): same locks, same limit lookup, same error (53400, same text), same triggers.
-- ROLLBACK: create or replace both functions with the 0010 / 0011 bodies.
create or replace function app_private.bookings_month_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_limit integer; v_tz text; v_count bigint; v_from timestamptz; v_to timestamptz;
begin
  perform pg_advisory_xact_lock(hashtextextended(new.company_id::text || 'max_bookings_per_month', 0));
  v_limit := app_private.entitlement_limit(new.company_id, 'max_bookings_per_month');
  if v_limit is null then return new; end if;
  select timezone into v_tz from public.company_settings where company_id = new.company_id;
  v_tz := coalesce(v_tz, 'UTC');
  v_from := date_trunc('month', now() at time zone v_tz) at time zone v_tz;
  v_to := (date_trunc('month', now() at time zone v_tz) + interval '1 month') at time zone v_tz;
  select count(*) into v_count from public.bookings b
   where b.company_id = new.company_id and b.created_at >= v_from and b.created_at < v_to;
  if v_count >= v_limit then
    raise exception 'plan limit reached: max_bookings_per_month (%)', v_limit using errcode = '53400';
  end if;
  return new;
end $$;

create or replace function app_private.trips_month_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_limit integer; v_tz text; v_count bigint; v_month timestamp; v_from timestamptz; v_to timestamptz;
begin
  select timezone into v_tz from public.company_settings where company_id = new.company_id;
  v_tz := coalesce(v_tz, 'UTC');
  v_month := date_trunc('month', new.departure_at at time zone v_tz);
  if tg_op = 'UPDATE' and date_trunc('month', old.departure_at at time zone v_tz) = v_month then return new; end if;   -- not moving into another month
  perform pg_advisory_xact_lock(hashtextextended(new.company_id::text || 'max_trips_per_month', 0));
  v_limit := app_private.entitlement_limit(new.company_id, 'max_trips_per_month');
  if v_limit is null then return new; end if;
  v_from := v_month at time zone v_tz;
  v_to := (v_month + interval '1 month') at time zone v_tz;
  select count(*) into v_count from public.trips t
   where t.company_id = new.company_id and t.status <> 'cancelled' and t.id <> new.id
     and t.departure_at >= v_from and t.departure_at < v_to;
  if v_count >= v_limit then
    raise exception 'plan limit reached: max_trips_per_month (%)', v_limit using errcode = '53400';
  end if;
  return new;
end $$;
