-- 95: `authenticated` can only read the five relations that hosted over-granted (0102). Table grants are not covered by RLS tests, so they are asserted directly.
select t.as_admin();
delete from t.results where name like 's95: %';
select t.eq('s95: ' || r || ' still readable', has_table_privilege('authenticated', 'public.' || r, 'select'), true)
  from unnest(array['notification_events', 'notification_preferences', 'booking_list', 'route_subscription_list', 'my_company']) r;
select t.eq('s95: ' || r || ' has no write, truncate, trigger, references or maintain',
  has_table_privilege('authenticated', 'public.' || r, 'insert') or has_table_privilege('authenticated', 'public.' || r, 'update') or has_table_privilege('authenticated', 'public.' || r, 'delete')
  or has_table_privilege('authenticated', 'public.' || r, 'truncate') or has_table_privilege('authenticated', 'public.' || r, 'trigger') or has_table_privilege('authenticated', 'public.' || r, 'references')
  or (case when current_setting('server_version_num')::int >= 170000 then has_table_privilege('authenticated', 'public.' || r, 'maintain') else false end), false)
  from unnest(array['notification_events', 'notification_preferences', 'booking_list', 'route_subscription_list', 'my_company']) r;
select t.eq('s95: anon holds no privilege on them', (select count(*) from unnest(array['notification_events', 'notification_preferences', 'booking_list', 'route_subscription_list', 'my_company']) r
   where has_table_privilege('anon', 'public.' || r, 'select')), 0::bigint);
