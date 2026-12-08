-- 94: the range form used by the monthly limit triggers (0101) selects exactly the rows the old date_trunc form selected.
-- Probed with instants around month starts/ends (+-3 h every 15 min), including a DST change, in three zones.
select t.as_admin();
delete from t.results where name like 's94: %';
create or replace function t.s94_mismatches(p_tz text, p_now timestamptz) returns bigint language sql as $$
  with b as (
    select date_trunc('month', p_now at time zone p_tz) at time zone p_tz as v_from,
           (date_trunc('month', p_now at time zone p_tz) + interval '1 month') at time zone p_tz as v_to),
  probes as (
    select b.v_from + make_interval(mins => m) ts from b, generate_series(-180, 180, 15) m
    union all select b.v_to + make_interval(mins => m) from b, generate_series(-180, 180, 15) m)
  select count(*) from probes, b
   where (date_trunc('month', ts at time zone p_tz) = date_trunc('month', p_now at time zone p_tz)) is distinct from (ts >= b.v_from and ts < b.v_to)
$$;
select t.eq('s94: Cairo, mid-month', t.s94_mismatches('Africa/Cairo', '2026-12-15 12:00+00'), 0::bigint);
select t.eq('s94: Cairo, around the 2026 spring DST change (April)', t.s94_mismatches('Africa/Cairo', '2026-04-20 12:00+00'), 0::bigint);
select t.eq('s94: Cairo, around the 2026 autumn DST change (October)', t.s94_mismatches('Africa/Cairo', '2026-10-20 12:00+00'), 0::bigint);
select t.eq('s94: New York, March DST month', t.s94_mismatches('America/New_York', '2026-03-20 12:00+00'), 0::bigint);
select t.eq('s94: UTC', t.s94_mismatches('UTC', '2026-07-31 23:59+00'), 0::bigint);
select t.eq('s94: Kiritimati (UTC+14), month starts the day before in UTC', t.s94_mismatches('Pacific/Kiritimati', '2026-12-31 11:00+00'), 0::bigint);
select t.eq('s94: the trips form: first instant of the month of a departure, in the zone',
  ((date_trunc('month', timestamp '2026-12-01 00:30') at time zone 'Africa/Cairo') = timestamptz '2026-11-30 22:00+00'), true);
drop function t.s94_mismatches(text, timestamptz);
