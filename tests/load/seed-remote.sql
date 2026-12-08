-- Minimal seed for tests/load/volume-load.sh on a THROW-AWAY Supabase project (the test fixtures refuse to run on real Supabase, on purpose).
-- Same ids the script expects: company A (...101, professional plan, active, published), its owner (...002).
insert into auth.users (id, email) values ('00000000-0000-4000-8000-000000000002', 'owner-a@loadtest.invalid') on conflict do nothing;
insert into companies (id, name, slug, status) values ('00000000-0000-4000-8000-000000000101', 'Company A', 'company-a', 'active') on conflict do nothing;
insert into subscriptions (company_id, plan_id, status, billing_interval, current_period_start, current_period_end)
  select '00000000-0000-4000-8000-000000000101', p.id, 'active', 'monthly', now(), now() + interval '365 days' from plans p where p.code = 'professional'
  and not exists (select 1 from subscriptions s where s.company_id = '00000000-0000-4000-8000-000000000101');
insert into company_users (company_id, user_id, role_id)
  select '00000000-0000-4000-8000-000000000101', '00000000-0000-4000-8000-000000000002', r.id from roles r where r.key = 'owner'
  on conflict do nothing;
insert into domains (company_id, hostname, kind, is_primary, verification_status, verified_at, serving_status, activated_at)
  values ('00000000-0000-4000-8000-000000000101', 'a.loadtest.invalid', 'platform_subdomain', true, 'verified', now(), 'active', now()) on conflict do nothing;
insert into website_publications (company_id, version, snapshot, is_current) values ('00000000-0000-4000-8000-000000000101', 1, '{}', true) on conflict do nothing;
insert into website_settings (company_id, is_published) values ('00000000-0000-4000-8000-000000000101', true)
  on conflict (company_id) do update set is_published = true;
