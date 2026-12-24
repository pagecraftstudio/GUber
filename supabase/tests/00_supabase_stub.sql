-- SAFETY: these files create fake users/companies and change settings. They must NEVER run on a real Supabase project.
do $$ begin
  if to_regclass('auth.refresh_tokens') is not null or exists (select 1 from pg_extension where extname in ('supabase_vault','pg_graphql')) then
    raise exception 'REFUSING: this looks like a real Supabase project (GoTrue tables / Supabase extensions found). Run test suites only on a throw-away local Postgres (tests/integration/reset-db.sh).';
  end if;
end $$;
-- LOCAL TEST ONLY. Mimics the parts of Supabase the migrations rely on.
create schema if not exists extensions;
create schema if not exists auth;
do $$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin bypassrls; end if;
end $$;
create table if not exists auth.users (
  id uuid primary key default gen_random_uuid(),
  email text unique,
  raw_user_meta_data jsonb default '{}'::jsonb,
  email_confirmed_at timestamptz,
  phone text unique,   -- real GoTrue: users_phone_key UNIQUE(phone). The stub must be as strict.
  phone_confirmed_at timestamptz
);
create table if not exists auth.identities (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  provider text not null
);
create or replace function auth.uid() returns uuid language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''),
                  (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'))::uuid
$$;
grant usage on schema auth, extensions to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;

-- Storage stub (W1, 0048): the two tables and the RLS switch the media migration depends on. The real Supabase Storage adds more.
create schema if not exists storage;
create table if not exists storage.buckets (
  id text primary key, name text not null unique, public boolean not null default false,
  file_size_limit bigint, allowed_mime_types text[]
);
create table if not exists storage.objects (
  id uuid primary key default gen_random_uuid(), bucket_id text references storage.buckets(id),
  name text, owner uuid, metadata jsonb, created_at timestamptz default now(), unique (bucket_id, name)
);
alter table storage.objects enable row level security;
grant usage on schema storage to anon, authenticated, service_role;
grant select, insert, update, delete on storage.objects to authenticated;   -- real Supabase grants these; RLS decides
