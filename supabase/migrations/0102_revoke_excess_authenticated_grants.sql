-- 0102: remove table privileges that Supabase's default privileges gave `authenticated` on hosted but the repo never intended.
-- FOUND by the hosted-vs-repo drift check (2026-12-08): on hosted `authenticated` held every privilege (insert, update, delete, truncate, references, trigger, maintain)
--   on notification_events, notification_preferences, booking_list and route_subscription_list, and `maintain` on my_company. The repo grants SELECT only.
--   Not exploitable today (RLS has no write policy on the two tables, the two lists are security_invoker and not updatable, PostgREST cannot send TRUNCATE),
--   but one missing policy later would have turned it into a hole, and TRUNCATE ignores RLS.
-- 1) revoke the extra privileges on those five relations (SELECT stays).
-- 2) stop new tables from receiving them: future tables created by `postgres` in public no longer get table privileges for anon/authenticated by default.
--    Every migration already grants explicitly (the repo's tests run without the defaults), so nothing existing changes; a new table must now be granted on purpose.
-- ROLLBACK: grant the privileges back, and run: alter default privileges for role postgres in schema public grant all on tables to anon, authenticated.
revoke insert, update, delete, truncate, references, trigger on table
  public.notification_events, public.notification_preferences, public.booking_list, public.route_subscription_list, public.my_company
  from authenticated;
do $$ begin   -- `maintain` exists from PostgreSQL 17 (hosted); the local PG 16 test database has no such privilege
  if current_setting('server_version_num')::int >= 170000 then
    execute 'revoke maintain on table public.notification_events, public.notification_preferences, public.booking_list, public.route_subscription_list, public.my_company from authenticated';
  end if;
end $$;

alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
