# Sales agents: pilot runbook (Phase 7, Tama office)

Status: prepared, NOT executed. Every production step below needs the owner's explicit go-ahead.

## 0. Preconditions (check read-only before anything else)
- Migrations 0128 to 0137 applied (0137 = reports, PR #221). Check: `select count(*) from pg_proc where proname in ('agent_my_report','company_agent_report','platform_agent_report')` = 3.
- Cron job `expire-agent-booking-requests` active: `select active from cron.job where jobname = 'expire-agent-booking-requests'`.
- `select count(*) from app_private.tenant_guard_problems()` = 0.
- Vercel production deployment is the merge of PRs #217 to #221 and loads /agent, /dashboard/agents, /admin/agents.
- Pilot company chosen, with at least one route, one scheduled trip with free seats, and cancellation_window_hours set in its settings (it becomes the refund policy snapshot).

## 1. Pilot steps (plan section 19)
1. MALAKY (super admin) creates the agent "Tama office" with the owner's email (`admin_create_agent`) and activates it.
2. The agent owner signs in at /agent and adds the Tama branch and office staff with roles (sales_agent, accountant).
3. MALAKY proposes an agreement with the pilot company: base 5%, range set by MALAKY, cash first (add prepaid after the cash cycle works), weekly settlement.
4. The company accepts at /dashboard/agents, sets its rate inside the range, and picks the pilot routes only.
5. Dry run with a test customer: create request, company approves, agent records cash, show tickets, scan the ticket as the driver.
6. One refund request and one company rejection, one expiry (let a request sit 30 minutes).
7. After the first period ends: company creates the settlement, closes it, records the payment with the exact amount and a reference. The agent sees it on /agent/money.
8. Only then: prepaid. MALAKY records a small real top-up; run one prepaid sale and one refund.

## 2. Acceptance gates (stop if any fails)
- Section 18 matrix: suites 119 to 126 pass on the release commit (local full run: only the 6 known unrelated failures).
- Concurrency: `tests/concurrency/agents-concurrency.sh` passes on a database built from the same migrations (last seat, same key in parallel, wallet balance, approve vs reject, double refund, seat invariant).
- Money check after every settlement: for the agent and company, wallet `available + reserved` = topups - captures + refunds (ledger sums), and no commission entry is in two settlements (unique index).
- No audit gap: every dry-run action appears in the audit log with its `agent.*` action.

## 3. Watch list (run daily during the pilot, read-only)
- Stuck holds: `select count(*) from agent_booking_requests where status in ('pending_approval','approved_awaiting_payment') and hold_expires_at < now() - interval '5 minutes'` must be 0 (cron works).
- Seats drift: trips with `seats_booked <>` live booking seats must be 0.
- Wallets: `select * from agent_wallet_accounts where available_balance < 0 or reserved_balance < 0` must be empty.
- Open refunds older than a day, settlements stuck in `closed`.
- Vercel runtime errors on /agent/* and /dashboard/agents/*.

## 4. Kill switch (no deploy needed)
- Stop one agent selling: MALAKY sets the agreement to `suspended` or the agent to `suspended` (new requests refused; existing paid sales and tickets stay valid).
- Stop all: set every agreement to `suspended`. Existing bookings are unaffected; student and company-staff booking flows do not use these tables.
- Reverse a mistaken top-up: not supported in the UI (ledger is append-only). A correcting entry needs a reviewed migration; do not edit rows by hand.

## 5. Restore drill (before real money)
1. Take a Supabase backup or branch of production.
2. Restore into a scratch project, run the three money checks in section 2 and the tenant guard check.
3. Record the time it took and who did it. Do this once before step 8 (prepaid).

## 6. Known gaps to decide before wider rollout
- QR re-show issues a fresh token (hash-only storage); same-QR reprint needs encrypted token storage.
- Refund outside policy is allowed for the company (recorded); plan says "reject".
- A sale in a closed or settled settlement cannot be refunded; there is no correction entry yet.
- No admin RPC to freeze a single wallet; no rate limits on agent RPCs; no load test beyond the parallel-session script (it proves correctness under races, not throughput).
- Arabic copy on company and report screens needs native review.
