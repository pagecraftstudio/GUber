-- 0099: staff Google sign-in, phase 1 (database). Plan: docs/plans/STAFF-GOOGLE-SIGNIN-PLAN.md
-- Google stays CUSTOMER-ONLY unless a staff or driver account has explicitly switched it on for itself. This migration only stores that choice;
-- the server gate in /auth/confirm (phase 2) reads it. A flag never grants a role: roles still come only from company membership.
--   * public.staff_sign_in_methods: one row per account that ever made the choice. RLS lets an account read ITS OWN row; nobody writes it directly.
--   * public.set_my_google_sign_in(boolean): the only writer. Own account only, never for MALAKY platform users, only for accounts that belong to a
--     company (member or driver). Idempotent; the audit row is written only when the value changes.
-- RUNNER NOTE: no code depends on it yet; apply any time before phase 2 ships.
-- ROLLBACK: drop function public.set_my_google_sign_in(boolean); drop table public.staff_sign_in_methods;

create table public.staff_sign_in_methods (
  user_id        uuid primary key references public.profiles(id) on delete cascade,
  google_enabled boolean not null default false,
  enabled_at     timestamptz,
  updated_at     timestamptz not null default now()
);
alter table public.staff_sign_in_methods enable row level security;
revoke all on public.staff_sign_in_methods from public, anon, authenticated;
grant select on public.staff_sign_in_methods to authenticated;
create policy staff_sign_in_methods_read_own on public.staff_sign_in_methods for select to authenticated using (user_id = auth.uid());

create or replace function public.set_my_google_sign_in(p_enabled boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_company uuid;
  v_old boolean;
begin
  if v_uid is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if p_enabled is null then raise exception 'invalid value' using errcode = '22023'; end if;
  -- MALAKY platform accounts never use Google, whatever else they are.
  if app_private.platform_role() is not null then raise exception 'not allowed' using errcode = '42501'; end if;

  select cu.company_id into v_company from public.company_users cu where cu.user_id = v_uid and cu.status = 'active';
  if v_company is null then select d.company_id into v_company from public.drivers d where d.user_id = v_uid limit 1; end if;
  if v_company is null then raise exception 'not allowed' using errcode = '42501'; end if;

  select m.google_enabled into v_old from public.staff_sign_in_methods m where m.user_id = v_uid for update;
  if v_old is distinct from p_enabled then
    insert into public.staff_sign_in_methods as m (user_id, google_enabled, enabled_at, updated_at)
    values (v_uid, p_enabled, case when p_enabled then now() end, now())
    on conflict (user_id) do update set google_enabled = excluded.google_enabled,
      enabled_at = case when excluded.google_enabled then now() else m.enabled_at end, updated_at = now();
    perform app_private.write_audit('company_user', v_company, case when p_enabled then 'auth.google_enabled' else 'auth.google_disabled' end, 'user', v_uid, '{}'::jsonb);
  end if;
  return jsonb_build_object('enabled', p_enabled);
end $$;
revoke all on function public.set_my_google_sign_in(boolean) from public, anon;
grant execute on function public.set_my_google_sign_in(boolean) to authenticated;
