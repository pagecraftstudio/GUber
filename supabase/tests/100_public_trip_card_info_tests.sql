-- 100: public_trip_card_info (0110). Requires 01 fixtures + 05 + 08 (A u(101) active+published, bus u(221), driver u(231); B u(102) unpublished).
select t.as_admin();
delete from t.results where name like 's100: %';
update buses   set make = 'Mercedes', model = 'Tourismo', year = 2022 where id = t.u(221);
update drivers set full_name = '  Ahmed Mostafa Ali ', status = 'active' where id = t.u(231);
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(100001), t.u(101), 'S100 route', 'Fayoum', 'Cairo');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) values
  (t.u(100011), t.u(101), t.u(100001), 'S100 a', 1, 'pickup'), (t.u(100012), t.u(101), t.u(100001), 'S100 b', 2, 'dropoff');
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values
  (t.u(100101), t.u(101), t.u(100001), t.u(221), t.u(231), now() + interval '1001 days', now() + interval '1001 days 2 hours', 40, 5, 'scheduled'),
  (t.u(100102), t.u(101), t.u(100001), t.u(221), t.u(231), now() + interval '1002 days', now() + interval '1002 days 2 hours', 40, 5, 'draft');
create function t.s100(p_ids uuid[]) returns text language plpgsql as $$
declare r text;
begin perform t.as_anon();
  select coalesce(string_agg(trip_id::text || ':' || coalesce(bus_make, '-') || ':' || coalesce(bus_model, '-') || ':' || coalesce(bus_year::text, '-') || ':' || coalesce(driver_first_name, '-') || ':' || stop_count, ',' order by trip_id), '')
    into r from public.public_trip_card_info(p_ids);
  perform t.as_admin(); return r; end $$;
select t.eq('s100: public trip shows bus, first name only, stop count', t.s100(array[t.u(100101)]), t.u(100101)::text || ':Mercedes:Tourismo:2022:Ahmed:2');
select t.eq('s100: draft trip returns nothing', t.s100(array[t.u(100102)]), '');
select t.eq('s100: null and empty arrays return nothing', t.s100(null) || t.s100('{}'), '');
select t.eq('s100: unknown id returns nothing', t.s100(array[t.u(999999)]), '');
update drivers set status = 'inactive' where id = t.u(231);
select t.eq('s100: inactive driver is not named', t.s100(array[t.u(100101)]), t.u(100101)::text || ':Mercedes:Tourismo:2022:-:2');
update drivers set status = 'active' where id = t.u(231);
update companies set status = 'suspended', suspended_at = now(), suspension_reason = 'test' where id = t.u(101);
select t.eq('s100: suspended company returns nothing', t.s100(array[t.u(100101)]), '');
update companies set status = 'active', suspended_at = null, suspension_reason = null where id = t.u(101);
