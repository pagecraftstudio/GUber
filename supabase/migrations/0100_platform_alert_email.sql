-- 0100: email the platform admins when a scheduled job fails (phase 2 of the failed-job alert).
-- The in-app notice (0053) stays. This adds one email per job per hour, sent through the app's /api/internal/send-email route
-- (Resend) with pg_net, so a slow or failing mail provider can never block or break the job runner: net.http_post only queues the request.
--   * app_private.email_config  one row: the route URL and the shared secret (set by an operator, never in a migration; no row = no email).
--   * app_private.jobs.last_alert_at  the hourly dedupe for the email.
--   * recipients: active platform super_admin and support accounts, at their login email (max 5, the route's cap).
-- Rollback: create or replace app_private.notify_job_failed with the 0053 body; alter table app_private.jobs drop column last_alert_at;
--   drop function app_private.send_platform_email(text[], text, text); drop table app_private.email_config;
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net with schema extensions;
  else
    raise notice 'pg_net is not available: job-failure emails stay off until it is enabled (the in-app notice still works)';
  end if;
end $$;

create table app_private.email_config (
  id        boolean primary key default true check (id),
  endpoint  text not null check (endpoint ~ '^https://[^/]+/api/internal/send-email$'),
  secret    text not null check (length(secret) >= 32)
);
alter table app_private.email_config enable row level security;
revoke all on app_private.email_config from public, anon, authenticated;

alter table app_private.jobs add column last_alert_at timestamptz;

-- Queues one email. Returns quietly when not configured, when pg_net is missing, or when queuing fails: an alert must never break its caller.
create function app_private.send_platform_email(p_to text[], p_subject text, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare c app_private.email_config%rowtype;
begin
  select * into c from app_private.email_config;
  if not found or coalesce(array_length(p_to, 1), 0) = 0 then return; end if;
  if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then return; end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := 5000)'
    using c.endpoint, jsonb_build_object('to', to_jsonb(p_to), 'subject', p_subject, 'text', p_text),
          jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || c.secret);
exception when others then
  raise warning 'platform email not queued (%)', sqlstate;   -- sqlstate only: the message could echo the secret
end $$;
revoke all on function app_private.send_platform_email(text[], text, text) from public, anon, authenticated;

create or replace function app_private.notify_job_failed(p_job text) returns void
language plpgsql security definer set search_path = '' as $$
declare r record; v_to text[]; v_err text;
begin
  for r in select pu.user_id from public.platform_users pu join public.profiles p on p.id = pu.user_id
            where pu.is_active and p.is_active and pu.role in ('super_admin', 'support') loop
    perform app_private.enqueue_notification('platform.job_failed', r.user_id, null, jsonb_build_object('job', p_job), 'job', null,
                                             'platform.job_failed:' || p_job || ':' || to_char(date_trunc('hour', now()), 'YYYYMMDDHH24'), null);   -- at most once an hour per job
  end loop;

  -- email: the claim (last_alert_at) is one atomic update, so two overlapping runs cannot both send
  update app_private.jobs set last_alert_at = now()
   where name = p_job and (last_alert_at is null or last_alert_at < now() - interval '1 hour')
  returning last_error into v_err;
  if found then
    select array_agg(e.email) into v_to from (
      select u.email from public.platform_users pu join public.profiles p on p.id = pu.user_id join auth.users u on u.id = pu.user_id
       where pu.is_active and p.is_active and pu.role in ('super_admin', 'support') and u.email is not null order by u.email limit 5) e;
    perform app_private.send_platform_email(v_to, '[MASAR] Job failed: ' || p_job,
      'The scheduled job "' || p_job || '" failed at ' || to_char(now() at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC.' || chr(10) || chr(10) ||
      'Error: ' || coalesce(v_err, 'unknown') || chr(10) || chr(10) ||
      'It will be retried on its normal schedule. You get at most one email per job per hour. Details: platform admin > Jobs.');
  end if;
end $$;
revoke all on function app_private.notify_job_failed(text) from public, anon, authenticated;
