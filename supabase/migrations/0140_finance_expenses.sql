-- 0140: company finance, Phase 2: expenses, categories and receipts.
--
-- Decisions
--  * Per-company categories (expense_categories). Six defaults are seeded for every company (and for new companies by a trigger); a company may add its own,
--    rename or deactivate them. account_code is a free field the accountant fills so the Phase 5 export can map a category to their software.
--  * expenses is APPEND-ONLY, like the payment ledger. No edit: a mistake is voided (a 'reversal' row that points at the original, once, with a reason) and re-entered.
--    The reversal keeps the original spent_on and amount, so a day's net is always the sum of its rows. Phase 5 (month close) decides how a void after close is dated.
--  * An expense may be tied to a bus, trip, route and/or driver (same-company composite FKs). Profit (Phase 3) attributes an expense to a trip first, then to its
--    bus/route; nothing is ever allocated implicitly.
--  * Currency is the company's currency at entry time. Amount > 0, two decimals, spent_on not more than 1 day in the future (company timezone slack).
--  * Receipts: private bucket expense-receipts, PNG/JPEG/WebP/PDF, 5 MB. Path <company>/<expense>/<uuid>.<ext>. A user may upload an object only under an expense of
--    their own company that exists, if they hold finance.write and the plan has finance; max 3 per expense. The row in expense_receipts is written by an RPC that
--    checks the object really exists and copies its size and type from Storage. Reading needs finance.read. No deletes (append-only).
--  * Every write needs finance.write AND the plan feature; the company comes from the caller, never from input; every write is audited.
--
-- ROLLBACK: drop functions public.finance_save_category, finance_add_expense, finance_void_expense, finance_register_receipt, finance_expenses,
--   app_private.finance_company, app_private.can_upload_receipt, app_private.can_read_receipt, app_private.seed_expense_categories, app_private.companies_seed_categories;
--   drop trigger companies_seed_categories on companies; drop policies receipts_* on storage.objects; delete bucket expense-receipts (only when empty);
--   drop table expense_receipts, expenses, expense_categories.
set search_path = public, extensions;

-- ---------- categories ----------
create table expense_categories (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  code text check (code is null or code in ('fuel', 'driver_pay', 'maintenance', 'tolls', 'insurance', 'other')),
  name text not null check (length(trim(name)) between 1 and 80),
  account_code text check (account_code is null or length(account_code) between 1 and 40),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (company_id, id)
);
create unique index expense_categories_name_uq on expense_categories (company_id, lower(name));
create unique index expense_categories_code_uq on expense_categories (company_id, code) where code is not null;

create or replace function app_private.seed_expense_categories(p_company uuid) returns void language sql security definer set search_path = '' as $$
  insert into public.expense_categories (company_id, code, name)
  select p_company, v.code, v.name from (values ('fuel', 'Fuel'), ('driver_pay', 'Driver pay'), ('maintenance', 'Maintenance'),
    ('tolls', 'Tolls and parking'), ('insurance', 'Insurance and licences'), ('other', 'Other')) v(code, name)
  on conflict do nothing
$$;
revoke all on function app_private.seed_expense_categories(uuid) from public, anon, authenticated;
select app_private.seed_expense_categories(id) from companies;
create or replace function app_private.companies_seed_categories() returns trigger language plpgsql security definer set search_path = '' as $$
begin perform app_private.seed_expense_categories(new.id); return new; end $$;
revoke all on function app_private.companies_seed_categories() from public, anon, authenticated;
create trigger companies_seed_categories after insert on companies for each row execute function app_private.companies_seed_categories();

-- ---------- expenses ----------
create table expenses (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  kind text not null default 'expense' check (kind in ('expense', 'reversal')),
  reverses_id uuid,
  category_id uuid not null,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null,
  spent_on date not null,
  vendor text check (vendor is null or length(vendor) <= 120),
  note text check (note is null or length(note) <= 500),
  reason text check (reason is null or length(reason) between 3 and 300),
  bus_id uuid, trip_id uuid, route_id uuid, driver_id uuid,
  created_by uuid references profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (company_id, id),
  constraint expenses_category_fk foreign key (company_id, category_id) references expense_categories(company_id, id) on delete restrict,
  constraint expenses_bus_fk foreign key (company_id, bus_id) references buses(company_id, id) on delete restrict,
  constraint expenses_trip_fk foreign key (company_id, trip_id) references trips(company_id, id) on delete restrict,
  constraint expenses_route_fk foreign key (company_id, route_id) references routes(company_id, id) on delete restrict,
  constraint expenses_driver_fk foreign key (company_id, driver_id) references drivers(company_id, id) on delete restrict,
  constraint expenses_reverses_fk foreign key (company_id, reverses_id) references expenses(company_id, id) on delete restrict,
  constraint expenses_shape check ((kind = 'expense' and reverses_id is null and reason is null) or (kind = 'reversal' and reverses_id is not null and reason is not null))
);
create unique index expenses_void_once on expenses (reverses_id) where kind = 'reversal';
create index expenses_company_day_idx on expenses (company_id, spent_on desc);
create index expenses_trip_idx on expenses (company_id, trip_id) where trip_id is not null;
create index expenses_bus_idx on expenses (company_id, bus_id) where bus_id is not null;

create table expense_receipts (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references companies(id) on delete restrict,
  expense_id uuid not null,
  storage_path text not null unique,
  mime_type text not null,
  size_bytes bigint not null check (size_bytes > 0),
  uploaded_by uuid references profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint expense_receipts_expense_fk foreign key (company_id, expense_id) references expenses(company_id, id) on delete restrict
);
create index expense_receipts_expense_idx on expense_receipts (company_id, expense_id);

create or replace function app_private.finance_append_only() returns trigger language plpgsql set search_path = '' as $$
begin raise exception 'finance records are append-only: add a correcting entry instead' using errcode = '23514'; end $$;
revoke all on function app_private.finance_append_only() from public, anon, authenticated;
create trigger expenses_append_only before update or delete on expenses for each row execute function app_private.finance_append_only();
create trigger expense_receipts_append_only before update or delete on expense_receipts for each row execute function app_private.finance_append_only();

do $g$ declare t text; begin
  foreach t in array array['expense_categories', 'expenses', 'expense_receipts'] loop
    execute format('create trigger "000_tenant_guard" before insert or update on public.%I for each row execute function app_private.tenant_guard()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy finance_select on public.%I for select to authenticated using (app_private.finance_can(company_id, ''finance.read''))', t);
    execute format('create policy platform_select on public.%I for select to authenticated using (app_private.is_platform_user())', t);
  end loop;
end $g$;

-- RLS policies run as the caller, so they need to execute finance_can (it only answers for the caller's own memberships).
grant execute on function app_private.finance_can(uuid, text) to authenticated;

-- ---------- helper: the caller's company where they hold a finance permission AND the plan has finance ----------
create or replace function app_private.finance_company(p_perm text) returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  select c into v from app_private.current_company_ids() c where app_private.finance_can(c, p_perm) order by c limit 1;
  if v is null then raise exception 'forbidden' using errcode = '42501'; end if;
  return v;
end $$;
revoke all on function app_private.finance_company(text) from public, anon, authenticated;

-- ---------- categories ----------
create function public.finance_save_category(p_id uuid, p_name text, p_account_code text, p_active boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); v_name text := trim(coalesce(p_name, '')); v_code text := nullif(trim(coalesce(p_account_code, '')), ''); v_id uuid; c public.expense_categories%rowtype;
begin
  if length(v_name) not between 1 and 80 or (v_code is not null and length(v_code) > 40) or p_active is null then raise exception 'invalid input' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.expense_categories (company_id, name, account_code, is_active) values (v_co, v_name, v_code, p_active) returning id into v_id;
  else
    select * into c from public.expense_categories where id = p_id and company_id = v_co for update;
    if not found then raise exception 'category not found' using errcode = 'P0002'; end if;
    update public.expense_categories set name = v_name, account_code = v_code, is_active = p_active where id = p_id;
    v_id := p_id;
  end if;
  perform app_private.write_audit('company_user', v_co, 'finance.category_saved', 'expense_category', v_id, jsonb_build_object('name', v_name, 'active', p_active));
  return jsonb_build_object('id', v_id);
exception when unique_violation then raise exception 'a category with that name already exists' using errcode = '23505';
end $$;

-- ---------- add / void ----------
create function public.finance_add_expense(p_category uuid, p_amount numeric, p_spent_on date, p_vendor text, p_note text,
  p_bus uuid, p_trip uuid, p_route uuid, p_driver uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); v_cur text; v_id uuid; v_tz text; v_today date;
begin
  if p_amount is null or p_amount <= 0 or p_amount <> round(p_amount, 2) or p_amount >= 10000000000 or p_spent_on is null then raise exception 'invalid input' using errcode = '22023'; end if;
  select coalesce(s.currency, 'EGP'), coalesce(s.timezone, 'Africa/Cairo') into v_cur, v_tz from (select 1) x left join public.company_settings s on s.company_id = v_co;
  v_today := (now() at time zone v_tz)::date;
  if p_spent_on > v_today + 1 then raise exception 'date is in the future' using errcode = '22023'; end if;
  if not exists (select 1 from public.expense_categories where id = p_category and company_id = v_co and is_active) then raise exception 'category not found' using errcode = 'P0002'; end if;
  insert into public.expenses (company_id, category_id, amount, currency, spent_on, vendor, note, bus_id, trip_id, route_id, driver_id, created_by)
  values (v_co, p_category, p_amount, v_cur, p_spent_on, nullif(trim(coalesce(p_vendor, '')), ''), nullif(trim(coalesce(p_note, '')), ''), p_bus, p_trip, p_route, p_driver, auth.uid())
  returning id into v_id;   -- the composite FKs refuse a bus/trip/route/driver of another company (23503)
  perform app_private.write_audit('company_user', v_co, 'finance.expense_added', 'expense', v_id, jsonb_build_object('amount', p_amount, 'spent_on', p_spent_on));
  return jsonb_build_object('id', v_id);
end $$;

create function public.finance_void_expense(p_expense uuid, p_reason text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); e public.expenses%rowtype; v_id uuid; v_reason text := trim(coalesce(p_reason, ''));
begin
  if length(v_reason) not between 3 and 300 then raise exception 'a reason is required' using errcode = '22023'; end if;
  select * into e from public.expenses where id = p_expense and company_id = v_co and kind = 'expense' for update;
  if not found then raise exception 'expense not found' using errcode = 'P0002'; end if;
  if exists (select 1 from public.expenses r where r.reverses_id = e.id) then raise exception 'already voided' using errcode = '23514'; end if;
  insert into public.expenses (company_id, kind, reverses_id, category_id, amount, currency, spent_on, reason, bus_id, trip_id, route_id, driver_id, created_by)
  values (v_co, 'reversal', e.id, e.category_id, e.amount, e.currency, e.spent_on, v_reason, e.bus_id, e.trip_id, e.route_id, e.driver_id, auth.uid()) returning id into v_id;
  perform app_private.write_audit('company_user', v_co, 'finance.expense_voided', 'expense', e.id, jsonb_build_object('amount', e.amount, 'reason', v_reason));
  return jsonb_build_object('id', v_id);
end $$;

-- ---------- receipts ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('expense-receipts', 'expense-receipts', false, 5242880, array['image/png', 'image/jpeg', 'image/webp', 'application/pdf'])
on conflict (id) do update set public = false, file_size_limit = 5242880, allowed_mime_types = array['image/png', 'image/jpeg', 'image/webp', 'application/pdf'];

create or replace function app_private.receipt_parts(p_name text, out company uuid, out expense uuid) language plpgsql immutable set search_path = '' as $$
begin
  if p_name !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f-]{36}\.(png|jpg|webp|pdf)$' then return; end if;
  company := split_part(p_name, '/', 1)::uuid; expense := split_part(p_name, '/', 2)::uuid;
end $$;
revoke all on function app_private.receipt_parts(text) from public, anon, authenticated;

create or replace function app_private.can_upload_receipt(p_name text) returns boolean language sql stable security definer set search_path = '' as $$
  select p.company is not null and app_private.finance_can(p.company, 'finance.write')
     and exists (select 1 from public.expenses e where e.id = p.expense and e.company_id = p.company and e.kind = 'expense')
     and (select count(*) from public.expense_receipts r where r.expense_id = p.expense) < 3
  from app_private.receipt_parts(p_name) p
$$;
create or replace function app_private.can_read_receipt(p_name text) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.company is not null and app_private.finance_can(p.company, 'finance.read') from app_private.receipt_parts(p_name) p), false)
$$;
revoke all on function app_private.can_upload_receipt(text), app_private.can_read_receipt(text) from public, anon;
grant execute on function app_private.can_upload_receipt(text), app_private.can_read_receipt(text) to authenticated;
create policy receipts_insert on storage.objects for insert to authenticated with check (bucket_id = 'expense-receipts' and app_private.can_upload_receipt(name));
create policy receipts_select on storage.objects for select to authenticated using (bucket_id = 'expense-receipts' and app_private.can_read_receipt(name));

create function public.finance_register_receipt(p_expense uuid, p_path text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.write'); p record; o record; v_id uuid;
begin
  select * into p from app_private.receipt_parts(p_path);
  if p.company is distinct from v_co or p.expense is distinct from p_expense then raise exception 'invalid receipt path' using errcode = '22023'; end if;
  if not exists (select 1 from public.expenses where id = p_expense and company_id = v_co and kind = 'expense') then raise exception 'expense not found' using errcode = 'P0002'; end if;
  select (metadata->>'mimetype') mime, (metadata->>'size')::bigint size into o from storage.objects where bucket_id = 'expense-receipts' and name = p_path;
  if o.mime is null or o.size is null then raise exception 'file not uploaded' using errcode = 'P0002'; end if;
  if (select count(*) from public.expense_receipts where expense_id = p_expense) >= 3 then raise exception 'too many receipts' using errcode = '23514'; end if;
  insert into public.expense_receipts (company_id, expense_id, storage_path, mime_type, size_bytes, uploaded_by) values (v_co, p_expense, p_path, o.mime, o.size, auth.uid()) returning id into v_id;
  perform app_private.write_audit('company_user', v_co, 'finance.receipt_added', 'expense', p_expense, jsonb_build_object('mime', o.mime, 'size', o.size));
  return jsonb_build_object('id', v_id);
end $$;

-- ---------- list ----------
create function public.finance_expenses(p_from date, p_to date)
returns table (id uuid, spent_on date, category_id uuid, category_name text, amount numeric, currency text, vendor text, note text, bus_id uuid, bus_label text, trip_id uuid, route_id uuid, route_name text, driver_id uuid,
               voided boolean, void_reason text, receipts jsonb, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_co uuid := app_private.finance_company('finance.read');
begin
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then raise exception 'invalid range' using errcode = '22023'; end if;
  return query
    select e.id, e.spent_on, e.category_id, c.name::text, e.amount, e.currency::text, e.vendor, e.note, e.bus_id, b.plate_number::text, e.trip_id, e.route_id, r.name::text, e.driver_id,
           (v.id is not null), v.reason,
           coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'path', x.storage_path, 'mime', x.mime_type) order by x.created_at) from public.expense_receipts x where x.expense_id = e.id), '[]'::jsonb),
           e.created_at
    from public.expenses e
    join public.expense_categories c on c.id = e.category_id
    left join public.expenses v on v.reverses_id = e.id
    left join public.buses b on b.id = e.bus_id
    left join public.routes r on r.id = e.route_id
    where e.company_id = v_co and e.kind = 'expense' and e.spent_on between p_from and p_to
    order by e.spent_on desc, e.created_at desc;
end $$;

revoke all on function public.finance_save_category(uuid, text, text, boolean), public.finance_add_expense(uuid, numeric, date, text, text, uuid, uuid, uuid, uuid),
  public.finance_void_expense(uuid, text), public.finance_register_receipt(uuid, text), public.finance_expenses(date, date) from public, anon;
grant execute on function public.finance_save_category(uuid, text, text, boolean), public.finance_add_expense(uuid, numeric, date, text, text, uuid, uuid, uuid, uuid),
  public.finance_void_expense(uuid, text), public.finance_register_receipt(uuid, text), public.finance_expenses(date, date) to authenticated;
