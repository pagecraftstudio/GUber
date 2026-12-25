-- 0144: finance Phase 6, covering indexes for the foreign keys the finance screens and RPCs actually join on
-- (Supabase performance advisor, unindexed_foreign_keys). created_by-style keys are left out on purpose: profiles are never hard-deleted, so no scan happens.
-- ROLLBACK: drop index each name below.
set search_path = public, extensions;

create index if not exists expenses_category_idx on expenses (company_id, category_id);
create index if not exists expenses_route_idx on expenses (company_id, route_id) where route_id is not null;
create index if not exists expenses_driver_idx on expenses (company_id, driver_id) where driver_id is not null;
create index if not exists payroll_lines_run_idx on payroll_lines (company_id, run_id);
create index if not exists payroll_lines_driver_idx on payroll_lines (company_id, driver_id);
create index if not exists payroll_payments_expense_idx on payroll_payments (company_id, expense_id);
