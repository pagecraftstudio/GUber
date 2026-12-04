-- 91: S9a lock-order lint (0097). A row lock and a rate-limit counter row taken in opposite orders by two RPCs that share a counter key
-- deadlock for one user (40P01). Rule since 0090: the counter is hit AFTER the first row lock. The real race is shuttle-close-race.sh (end vs close).
select t.as_admin();
delete from t.results where name like 's91: %';
create temp table s91_fn as
  select p.proname, (regexp_match(p.prosrc, 'rate_limit_hit\(''([a-z._]+)''\)'))[1] as k,
         position('rate_limit_hit' in p.prosrc) as rl,
         least(nullif(position('for update' in lower(p.prosrc)), 0), nullif(position('for share' in lower(p.prosrc)), 0), nullif(position('shuttle_lock_' in p.prosrc), 0)) as lk
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'app_private') and p.proname like 'shuttle%' and p.prosrc like '%rate_limit_hit%';
select t.eq('s91: a shuttle function was found for the lint', (select count(*) > 10 from s91_fn), true);
select t.eq('s91: shuttle.depart is hit after the lock in close_day and replace_driver',
  (select count(*) from s91_fn where proname in ('shuttle_close_day', 'shuttle_replace_driver') and rl > lk), 2::bigint);
select t.eq('s91: no counter key is hit before the lock in one RPC and after it in another',
  (select count(*) from (select k from s91_fn where lk is not null group by k having bool_or(rl < lk) and bool_or(rl > lk)) x), 0::bigint);
select t.eq('s91: the two flagged helpers pin search_path',
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app_private' and p.proname in ('subscription_notice_days', 'site_publish_guard') and p.proconfig::text like '%search_path%'), 2::bigint);
