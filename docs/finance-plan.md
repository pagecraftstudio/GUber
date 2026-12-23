# Company finance system — plan (draft for approval)

Decided with the user (2026-12-24): scope = revenue ledger, expenses, profit per trip/bus/route, driver cash and payroll. Depth = operational finance + export to accounting software (no double entry). Access = plan feature + new permissions (accountant role sees finance only).

## Principles
- Tenant isolation as everywhere: company_id derived from the row/auth, RLS select-only on tables, all writes via SECURITY DEFINER RPCs, tenant guard trigger, audit on every write.
- Money = numeric(12,2) EGP only. No float. Entries are append-only; a correction is a new reversing entry, never an update/delete.
- Do not duplicate source data. Revenue is READ from existing sources (bookings, booking_payments, subscriptions, shuttle payments, agent sales/settlements/refunds) through a view/RPC. Only NEW facts get new tables: expenses, driver pay, cash handovers, periods.
- Plan gate via plan feature flag (no hard-coded limits); new permissions finance.read, finance.write, finance.close, finance.export.

## Phases
1. **Model + revenue ledger (read)**: `finance_revenue_lines` view/RPC unifying booking cash/online, subscriptions, shuttle, agent sales (net of commission, refunds negative). Reconciles to source totals (test). Page: revenue by day/route/source.
2. **Expenses**: tables `expense_categories` (seedable per company), `expenses` (amount, date, category, optional bus_id/trip_id/route_id/driver_id, vendor, note, receipt in Storage with tenant policy, status posted/void via reversing row). Page: add/list/filter, receipts.
3. **Profit**: RPCs profit per trip, bus, route, period = revenue − attached expenses − agent commission. Unattached expenses shown as overhead and allocated by period only (no hidden allocation). Page + charts.
4. **Driver cash and payroll**: cash collected per driver per trip (from existing cash records), handover entries (driver gives cash to company, shortage/overage recorded), pay rules (per trip / monthly salary), advances and deductions, payroll run per month with approve/pay states, links to expenses. Page: handover desk, payroll runs.
5. **Periods and export**: month close (locks entries before the close date; reopen needs finance.close and is audited), CSV/Excel export of revenue, expenses, payroll with stable column layout + category mapping field for the accountant's system. Summary report PDF optional.
6. **Hardening**: concurrency script (double handover, double payroll approval), RLS isolation tests (A vs B on every table), plan-gate tests, advisor check, pilot with one company.

## Decisions I need before Phase 1
1. Subscription revenue: recognise when paid, or spread over the subscription period? (Recommend: when paid, v1.)
2. Online card/wallet payments: does the company receive them directly, or does MALAKY hold them? Affects whether they count as company cash or "due from MALAKY".
3. Driver pay model: per trip, monthly salary, or both?
4. Currency stays EGP only? (Recommended yes.)
5. Does the accountant role belong to the company roles table (new role) or reuse manager with finance permission only?
6. Export target: which software does your first company use (Excel only is fine for v1)?

## Not in scope
Double-entry, tax/VAT filing, bank feeds, payment-provider integration, invoicing customers.
