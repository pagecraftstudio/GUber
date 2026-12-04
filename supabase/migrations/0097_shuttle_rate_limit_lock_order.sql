-- 0097 S9a: lock-order fix. shuttle.depart's rate-limit counter row was taken BEFORE the day lock in close_day and replace_driver,
-- but AFTER the session lock in shuttle_begin / halt / replace_vehicle / resume (the rule since 0090). Same user, two actions at once:
-- A holds the counter and waits for the day, B holds the day and waits for the counter -> 40P01. Found by shuttle-close-race (end vs close).
-- Only the position of one statement moves in each function. Also pins search_path on two helpers the advisor flagged.

-- ROLLBACK: re-run the create or replace of shuttle_close_day from 0093 and of shuttle_replace_driver from 0089 (the old order re-opens the 40P01 deadlock);
-- alter function app_private.subscription_notice_days() reset search_path; alter function app_private.site_publish_guard() reset search_path;
CREATE OR REPLACE FUNCTION public.shuttle_close_day(p_day_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_company uuid; d public.shuttle_operating_days%rowtype; v_block jsonb; r record; v_sw jsonb; v_exp integer := 0; v_ns integer := 0;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if p_day_id is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select x.company_id into v_company from public.shuttle_operating_days x where x.id = p_day_id;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.operate') then raise exception 'day not found' using errcode = 'P0002'; end if;   -- authorize BEFORE the lock
  select * into d from public.shuttle_operating_days x where x.id = p_day_id for update;
  perform app_private.rate_limit_hit('shuttle.depart');   -- AFTER the day lock, like shuttle_begin: the counter row is never held while waiting for a lock
  if d.status in ('closed', 'reconciled') then
    return jsonb_build_object('outcome', 'already_closed', 'status', d.status, 'closed_at', d.closed_at, 'replayed', true); end if;
  if d.status <> 'open' then return jsonb_build_object('outcome', 'not_open', 'status', d.status, 'replayed', false); end if;

  perform 1 from public.shuttle_vehicle_sessions s where s.day_id = p_day_id order by s.id for update;
  v_block := app_private.shuttle_day_blockers(p_day_id);
  if (v_block ->> 'sessions_live')::int > 0 or (v_block ->> 'legs_in_transit')::int > 0 or (v_block ->> 'aboard')::int > 0 then
    return jsonb_build_object('outcome', 'blocked', 'blockers', v_block, 'replayed', false); end if;

  -- nobody is aboard and every bus is done: what is still requested or confirmed can never board
  for r in select x.id, x.session_id from public.shuttle_runs x where x.day_id = p_day_id order by x.id for update loop
    v_sw := app_private.shuttle_sweep_at_departure(r.id, v_company, p_day_id, r.session_id, 2147483647);
    v_exp := v_exp + (v_sw ->> 'expired')::int; v_ns := v_ns + (v_sw ->> 'no_show')::int;
  end loop;

  update public.shuttle_operating_days set status = 'closed', closed_at = now() where id = p_day_id;
  perform app_private.shuttle_log(v_company, p_day_id, null, 'day.closed', jsonb_build_object('expired', v_exp, 'no_show', v_ns));
  perform app_private.write_audit('company_user', v_company, 'shuttle_day.closed', 'shuttle_day', p_day_id, jsonb_build_object('expired', v_exp, 'no_show', v_ns));
  return jsonb_build_object('outcome', 'closed', 'status', 'closed', 'swept_expired', v_exp, 'swept_no_show', v_ns, 'replayed', false);
end $function$;

CREATE OR REPLACE FUNCTION public.shuttle_replace_driver(p_session uuid, p_new_driver uuid, p_reason text, p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_key text := btrim(coalesce(p_key, '')); v_reason text := btrim(coalesce(p_reason, ''));
  v_company uuid; v_s public.shuttle_vehicle_sessions%rowtype; v_day public.shuttle_operating_days%rowtype; v_drv public.drivers%rowtype;
  v_res jsonb; v_from timestamptz; v_end timestamptz; v_old uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if length(v_key) not between 1 and 100 or length(v_reason) not between 3 and 300 or p_new_driver is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select s.company_id into v_company from public.shuttle_vehicle_sessions s where s.id = p_session;
  if v_company is null or not app_private.has_permission(v_company, 'shuttle.assign') then raise exception 'session not found' using errcode = 'P0002'; end if;
  if not app_private.shuttle_enabled(v_company) then raise exception 'shuttle operations are not included in the plan' using errcode = '42501'; end if;
  v_s := app_private.shuttle_lock_session(p_session);
  if not app_private.has_permission(v_company, 'shuttle.assign') then raise exception 'session not found' using errcode = 'P0002'; end if;
  perform app_private.rate_limit_hit('shuttle.depart');   -- AFTER the session lock (see 0090)
  v_res := app_private.shuttle_replay(v_s.id, 'session.driver_replaced', v_key);
  if v_res is not null then return v_res || jsonb_build_object('replayed', true); end if;

  select * into v_day from public.shuttle_operating_days d where d.id = v_s.day_id;
  if v_day.status <> 'open' then raise exception 'day is not open' using errcode = '23514'; end if;
  if v_s.state = 'completed' then raise exception 'session is completed' using errcode = '23514'; end if;
  select * into v_drv from public.drivers d where d.id = p_new_driver and d.company_id = v_company;
  if not found then raise exception 'driver not found' using errcode = 'P0002'; end if;
  if v_drv.status <> 'active' then raise exception 'driver is not active' using errcode = '23514'; end if;
  if v_drv.id = v_s.current_driver_id then raise exception 'driver already drives this session' using errcode = '22023'; end if;
  if exists (select 1 from public.shuttle_vehicle_sessions s where s.company_id = v_company and s.current_driver_id = v_drv.id and s.state <> 'completed') then
    raise exception 'driver is already in a live shuttle session' using errcode = '23505'; end if;
  v_from := now();
  v_end := ((v_day.service_date + 1)::timestamp) at time zone v_day.tz;
  if v_from < v_end and exists (select 1 from public.trips t where t.company_id = v_company and t.driver_id = v_drv.id and t.status in ('scheduled', 'boarding', 'in_progress')
                                   and tstzrange(t.departure_at, t.blocked_until) && tstzrange(v_from, v_end)) then
    raise exception 'driver has a scheduled trip in that window' using errcode = '23514'; end if;

  v_old := v_s.current_driver_id;
  update public.shuttle_assignments set effective_to = now() where session_id = v_s.id and effective_to is null;
  insert into public.shuttle_assignments (company_id, session_id, vehicle_id, driver_id, reason, authorized_by)
  values (v_company, v_s.id, v_s.vehicle_id, v_drv.id, v_reason, auth.uid());
  update public.shuttle_vehicle_sessions set current_driver_id = v_drv.id where id = v_s.id;

  v_res := jsonb_build_object('session_id', v_s.id, 'old_driver_id', v_old, 'new_driver_id', v_drv.id, 'replayed', false);
  perform app_private.shuttle_log(v_company, v_s.day_id, v_s.id, 'session.driver_replaced', jsonb_build_object('result', v_res, 'reason', v_reason, 'state', v_s.state), null, v_key);
  perform app_private.write_audit('company_user', v_company, 'shuttle_session.driver_replaced', 'shuttle_session', v_s.id,
    jsonb_build_object('old_driver_id', v_old, 'new_driver_id', v_drv.id, 'reason', v_reason, 'state', v_s.state));
  return v_res;
end $function$;

alter function app_private.subscription_notice_days() set search_path = '';
alter function app_private.site_publish_guard() set search_path = '';
