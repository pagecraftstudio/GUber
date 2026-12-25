# Company finance: pilot runbook

Scope: Phases 1 to 6 (revenue ledger, expenses, profit, payroll, month close and export). Run it with ONE company first. Every hosted step (migrations, plan entitlement, DB writes) needs the owner's explicit approval; this document only lists them.

## 0. Before the pilot (read-only checks)
- Migrations 0138 to 0144 applied. `select count(*) from booking_payments where kind = 'opening'` equals `select count(*) from bookings where amount_paid > 0`.
- Every company has the six default categories, including `driver_pay` (payroll pay needs it).
- `tests/concurrency/finance-concurrency.sh` passed on a database that ran the full SQL suites (approve, pay, void and close races).
- Supabase advisors: no finance finding other than the known pattern "authenticated can execute SECURITY DEFINER function" (intended: each RPC checks the caller's permission and plan inside; anon has none, proven by suite 133).

## 1. Switch the company on
1. Pilot company on a plan with `feature_finance` (professional or enterprise), or add the entitlement to its live plan. Approval needed.
2. Give roles: owner (all four permissions), accountant (new role, all four plus read of bookings, trips, routes, buses, drivers), manager (read, write, export; no close).
3. Open Dashboard, Finance. A company without the plan sees "not included in your plan".

## 2. Setup (company staff, no support needed)
1. Expenses, Categories: rename or add categories, fill the accounting code the accountant uses (it goes to the export).
2. Payroll, Pay rules: per driver monthly salary and/or per-trip rate, with the start date.

## 3. First month, day to day
- Revenue tab: cash received (bookings, subscriptions, shuttle, agent sales, refunds, commission). Compare with the cash book for one week.
- Expenses: add with category and links (bus, route, driver); attach receipts (image or PDF, 5 MB, 3 per expense). A mistake is voided with a reason, never edited.
- Profit tab: per trip, bus, route. "Not assigned" holds money or costs with no link; totals always equal revenue minus expenses.

## 4. Month end
1. Payroll: Create run (drafts from completed trips), adjust bonus/advance/deduction, Approve (owner or accountant), Mark paid (writes one Driver pay expense per driver).
2. Close and export: Close the finished month (freezes expenses and payroll for that month), download Excel and the printable report (Save as PDF), send to the accountant.
3. Need a change after close: Reopen the latest month (reason required, audited), fix, close again. Voiding a closed-month expense is allowed without reopening: it is recorded on the first open day.

## 5. Acceptance checks for the pilot (all read-only SQL, run as support)
- Profit view totals equal Revenue minus Expenses for the same dates (all three views).
- Payroll paid total equals the sum of its Driver pay expenses (`payroll_payments` rows = lines with net > 0).
- After a close, the closed month's export is identical on two downloads a day apart (expenses and payroll); revenue may differ only for agent, shuttle or subscription rows whose date staff entered by hand.
- The accountant maps every category code once; no expense without a category exists (constraint).

## 6. Rollback
- UI: remove the plan entitlement; data stays (append-only), nothing is deleted.
- Database: each migration has a ROLLBACK note at its top; none are needed for a normal pilot. Never edit the ledgers by hand; correct with voids and reopen.

## 7. Known limits (accepted)
- Revenue is not frozen by a close; it is cash basis stamped when it happens.
- A paid payroll run is never reopened (void the expense, correct in the next run).
- Shuttle money has no trip or route, so it appears under "Not assigned" in profit.
- A receipt upload that succeeds but fails to register leaves an unused file in the company's folder.
- The printable report relies on the browser's Save as PDF (correct Arabic); there is no server-generated PDF.
- Arabic copy needs a native review.
