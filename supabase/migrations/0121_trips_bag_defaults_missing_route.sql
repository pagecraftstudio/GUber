-- 0121: fix found by running the SQL suites against 0113-0120 (suite 22).
-- PROBLEM: trips_bag_defaults (0114) copied route bag settings with SELECT INTO; when the route is not found (a route of another company, or an unknown id)
--   that assigns NULLs, so the insert failed with a not-null error (23502) instead of the foreign-key error (23503) the app maps to "invalid reference".
-- FIX: copy only when the route row exists; otherwise leave the defaults and let the foreign key reject the insert as before.
-- IMPACT: no data change; only the error code of an insert that was already refused.
-- ROLLBACK: recreate the 0114 definition.
set search_path = public, extensions;

create or replace function app_private.trips_bag_defaults() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  if new.bag_capacity = 0 and new.max_bags_per_passenger = 0 and not new.bag_only_enabled and new.bag_only_price is null then
    select rt.bag_capacity, rt.max_bags_per_passenger, rt.bag_only_enabled, rt.bag_only_price into r
      from public.routes rt where rt.id = new.route_id and rt.company_id = new.company_id;
    if found then
      new.bag_capacity := r.bag_capacity; new.max_bags_per_passenger := r.max_bags_per_passenger;
      new.bag_only_enabled := r.bag_only_enabled; new.bag_only_price := r.bag_only_price;
    end if;
  end if;
  return new;
end $$;
