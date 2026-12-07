-- 93: failed-job alert email (0100). Local Postgres has no pg_net, so net.http_post is a stub that records its calls.
select t.as_admin();
delete from t.results where name like 's93: %';
create schema if not exists net;
create table if not exists t.net_calls (id serial primary key, url text, body jsonb, headers jsonb);
delete from t.net_calls;
create or replace function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds integer default 5000)
returns bigint language plpgsql as $$ begin insert into t.net_calls (url, body, headers) values (url, body, headers); return 1; end $$;
update auth.users set email = 'admin93@test.dev' where id = t.u(1);
update auth.users set email = 'support93@test.dev' where id = t.u(9);
update auth.users set email = 'billing93@test.dev' where id = t.u(10);
update app_private.jobs set last_error = 'XX000: boom', last_alert_at = null where name = 'purge-old-notifications';

select app_private.notify_job_failed('purge-old-notifications');
select t.eq('s93: no config, no email', (select count(*) from t.net_calls), 0::bigint);

update app_private.jobs set last_alert_at = null where name = 'purge-old-notifications';
insert into app_private.email_config (endpoint, secret) values ('https://app.example.test/api/internal/send-email', repeat('k', 32));
select app_private.notify_job_failed('purge-old-notifications');
select t.eq('s93: one email queued', (select count(*) from t.net_calls), 1::bigint);
select t.eq('s93: goes to the route with the bearer secret', (select headers->>'Authorization' from t.net_calls), 'Bearer ' || repeat('k', 32));
select t.eq('s93: super admin and support are recipients, billing is not',
  (select array(select jsonb_array_elements_text(body->'to') order by 1) from t.net_calls), array['admin93@test.dev', 'support93@test.dev']);
select t.eq('s93: subject names the job', (select body->>'subject' from t.net_calls), '[MASAR] Job failed: purge-old-notifications');
select t.eq('s93: body carries the error', (select body->>'text' like '%XX000: boom%' from t.net_calls), true);

select app_private.notify_job_failed('purge-old-notifications');
select t.eq('s93: a second failure within the hour sends nothing', (select count(*) from t.net_calls), 1::bigint);
update app_private.jobs set last_alert_at = now() - interval '2 hours' where name = 'purge-old-notifications';
select app_private.notify_job_failed('purge-old-notifications');
select t.eq('s93: after an hour it sends again', (select count(*) from t.net_calls), 2::bigint);

-- an inactive admin is not emailed
update public.platform_users set is_active = false where user_id = t.u(9);
update app_private.jobs set last_alert_at = null where name = 'purge-old-notifications';
delete from t.net_calls;
select app_private.notify_job_failed('purge-old-notifications');
select t.eq('s93: deactivated support account is not emailed', (select array(select jsonb_array_elements_text(body->'to')) from t.net_calls), array['admin93@test.dev']);
update public.platform_users set is_active = true where user_id = t.u(9);

-- a broken mail queue never breaks the job runner
create or replace function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds integer default 5000)
returns bigint language plpgsql as $$ begin raise exception 'queue down'; end $$;
update app_private.jobs set last_alert_at = null where name = 'purge-old-notifications';
select t.eq('s93: a failing http_post is swallowed', t.err49($$select app_private.notify_job_failed('purge-old-notifications')$$) = 'NO ERROR', true);

-- nobody but the owner can read the secret
select t.as_user(t.u(1));
select t.raises('s93: the platform admin role cannot read the secret', $$select secret from app_private.email_config$$, '42501');
select t.as_admin();
select t.eq('s93: send function pins search_path', (select count(*) from pg_proc where proname = 'send_platform_email' and proconfig::text like '%search_path%'), 1::bigint);

delete from app_private.email_config;
drop schema net cascade;
drop table t.net_calls;
update app_private.jobs set last_error = null, last_alert_at = null where name = 'purge-old-notifications';
