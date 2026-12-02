-- 88: Continuous Shuttle S8c (migration 0094): the nine shuttle notices have EN + AR texts and are live. Harness style.
select t.as_admin();
delete from t.results where name like 's8c: %';
create temp table s8c_keys(k text primary key, params text[]);
insert into s8c_keys values
  ('shuttle.request_received', array['name','seats']), ('shuttle.booking_confirmed', array['seats','from','to','reason']), ('shuttle.booking_rejected', array['seats','from','to','reason']),
  ('shuttle.booking_expired', array['seats','from','to']), ('shuttle.vehicle_changed', array['plate']), ('shuttle.driver_changed', array['plate','driver']),
  ('shuttle.payment_due', array['amount']), ('shuttle.leg_overdue', array['plate','minutes','reason']), ('shuttle.halted', array['plate','minutes','reason']);
create or replace function t.ph88(x text) returns text[] language sql immutable as $$ select coalesce(array_agg(distinct m[1] order by m[1]), '{}') from regexp_matches(x, '\{\{([a-z_]+)\}\}', 'g') m $$;
grant execute on function t.ph88(text) to authenticated, anon;

select t.eq('s8c: all nine shuttle events are live', (select count(*) from notification_events where key like 'shuttle.%' and is_live)::text, '9');
select t.eq('s8c: every key has exactly one active platform in_app text per language (en, ar)', (select count(*) from s8c_keys k where
  (select count(*) from notification_templates n where n.company_id is null and n.key = k.k and n.channel = 'in_app' and n.is_active and n.locale = 'en') = 1
  and (select count(*) from notification_templates n where n.company_id is null and n.key = k.k and n.channel = 'in_app' and n.is_active and n.locale = 'ar') = 1)::text, '9');
select t.eq('s8c: a text only uses parameters the producer passes', (select count(*) from notification_templates n join s8c_keys k on k.k = n.key
  where n.company_id is null and not (t.ph88(n.subject || ' ' || n.body) <@ k.params))::text, '0');
select t.eq('s8c: Arabic and English use the same placeholders', (select count(*) from notification_templates e join notification_templates a on a.key = e.key and a.channel = e.channel and a.company_id is null
  where e.company_id is null and e.locale = 'en' and a.locale = 'ar' and e.key like 'shuttle.%' and t.ph88(e.body) is distinct from t.ph88(a.body))::text, '0');
select t.eq('s8c: no markup in any text (plain text only)', (select count(*) from notification_templates where company_id is null and key like 'shuttle.%' and (subject ~ '[<>]' or body ~ '[<>]'))::text, '0');
select t.eq('s8c: every text renders with sample values and leaves no placeholder behind', (select count(*) from notification_templates n
  where n.company_id is null and n.key like 'shuttle.%' and (app_private.render_notice(n.subject, '{"name":"N","seats":2,"from":"A","to":"B","reason":"R","plate":"P","driver":"D","amount":"9.50","minutes":"45"}'::jsonb) like '%{{%'
    or app_private.render_notice(n.body, '{"name":"N","seats":2,"from":"A","to":"B","reason":"R","plate":"P","driver":"D","amount":"9.50","minutes":"45"}'::jsonb) like '%{{%'))::text, '0');
select t.eq('s8c: a missing value renders empty (rejection without a reason)', (select app_private.render_notice(body, '{"seats":1,"from":"A","to":"B"}'::jsonb) from notification_templates where company_id is null and key = 'shuttle.booking_rejected' and locale = 'en'), '1 seat(s) from A to B could not be confirmed.');

-- delivery in the user's language
update profiles set locale = 'ar' where id = t.u(8);
update profiles set locale = 'en' where id = t.u(9);
select t.eq('s8c: an Arabic user gets the Arabic text, an English user the English one', (select (app_private.enqueue_notification('shuttle.payment_due', t.u(8), t.u(101), '{"amount":"12.00"}'::jsonb, 'shuttle_booking', t.u(8801), 's8c-pd-ar', '/my-bookings/shuttle')
  + app_private.enqueue_notification('shuttle.payment_due', t.u(9), t.u(101), '{"amount":"12.00"}'::jsonb, 'shuttle_booking', t.u(8802), 's8c-pd-en', '/my-bookings/shuttle'))::text), '2');
select t.eq('s8c: subjects by language, amount filled, link kept', (select string_agg(subject || '|' || (body like '%12.00%')::text || '|' || link, ' ; ' order by dedupe_key) from notifications where dedupe_key in ('s8c-pd-ar', 's8c-pd-en')),
  'ما زال عليك أجرة الشاتل|true|/my-bookings/shuttle ; You still owe the shuttle fare|true|/my-bookings/shuttle');
select t.eq('s8c: the same dedupe key adds nothing (a replay stays quiet)', (select app_private.enqueue_notification('shuttle.payment_due', t.u(8), t.u(101), '{"amount":"12.00"}'::jsonb, 'shuttle_booking', t.u(8801), 's8c-pd-ar', '/my-bookings/shuttle'))::text, '0');

delete from notifications where dedupe_key in ('s8c-pd-ar', 's8c-pd-en');
