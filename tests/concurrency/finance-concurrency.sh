#!/usr/bin/env bash
# Finance Phase 6: real parallel-session checks for payroll, void and month close. Needs a database that already ran the full SQL suites (fixtures + 131 pay rules).
# Usage: DB=bus_sql PGHOST=/tmp PGPORT=5433 PGUSER=postgres tests/concurrency/finance-concurrency.sh
# Each race starts several psql sessions at the same moment against committed data. Exits non-zero if an invariant breaks. It reopens what it closes.
set -uo pipefail
DB="${DB:-bus_sql}"; ROUNDS="${ROUNDS:-6}"; OUT="$(mktemp -d)"; FAIL=0
q() { psql -X -q -At -d "$DB" "$@"; }
ok() { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; FAIL=1; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
call() { psql -X -q -At -d "$DB" -c "select t.as_user(t.u($2))" -c "$3" >"$OUT/$1.out" 2>"$OUT/$1.err"; }
succ() { local n=0; for f in "$@"; do [ -s "$OUT/$f.out" ] && grep -q '{' "$OUT/$f.out" && n=$((n+1)); done; echo "$n"; }

q -c "select t.as_admin(); create table if not exists t.c8 (k text primary key, v text); grant all on t.c8 to authenticated; truncate t.c8;" >/dev/null
q -c "select t.as_admin(); insert into t.ids select 'c8_cat', id from expense_categories where company_id = t.u(101) and code = 'fuel' on conflict do nothing" >/dev/null
CAT=$(q -c "select t.as_admin(); select id from expense_categories where company_id = t.u(101) and code = 'fuel'" | tail -1)
[ -n "$CAT" ] || { echo "FAIL - fixtures missing (run the full SQL suites first)"; exit 1; }

# a draft payroll run for a month that has none (2..12 months back, inside the 131 pay rules)
newrun() { local m; for m in $(seq 2 12); do
    local d; d=$(q -c "select (date_trunc('month', now()) - interval '$m month')::date")
    if [ "$(q -c "select count(*) from payroll_runs where company_id = t.u(101) and period_month = '$d'")" = "0" ]; then
      call mk 2 "select public.finance_payroll_create('$d')"; local id; id=$(grep -o '[0-9a-f-]\{36\}' "$OUT/mk.out" | head -1); [ -n "$id" ] && { echo "$id"; return; }
    fi; done; }

# 1. approve the same draft run from 4 sessions at once: exactly one wins
for i in $(seq 1 "$ROUNDS"); do
  RUN=$(newrun); [ -n "$RUN" ] || { bad "round $i: could not create a run"; continue; }
  for k in 1 2 3 4; do call a$k 2 "select public.finance_payroll_approve('$RUN')" & done; wait
  chk "approve race round $i: one winner" "$(succ a1 a2 a3 a4)" "1"
  # 2. pay the approved run from 4 sessions at once: one winner, one expense per paid line, no double payment
  for k in 1 2 3 4; do call p$k 2 "select public.finance_payroll_pay('$RUN', current_date)" & done; wait
  chk "pay race round $i: one winner" "$(succ p1 p2 p3 p4)" "1"
  chk "pay round $i: expenses = lines with net > 0" "$(q -c "select count(*) from payroll_payments pp join payroll_lines l on l.id = pp.line_id where l.run_id = '$RUN'")" "$(q -c "select count(*) from payroll_lines where run_id = '$RUN' and net > 0")"
  chk "pay round $i: every payment has exactly one expense" "$(q -c "select count(distinct expense_id) = count(*) from payroll_payments pp join payroll_lines l on l.id = pp.line_id where l.run_id = '$RUN'")" "t"
  chk "pay round $i: run ends paid" "$(q -c "select status from payroll_runs where id = '$RUN'")" "paid"
done

# 3. void the same expense from 4 sessions: exactly one reversal row
for i in $(seq 1 "$ROUNDS"); do
  call ex 2 "select public.finance_add_expense('$CAT', 12.34, current_date, 'c8-void-$RANDOM', null, null, null, null, null)"; EXP=$(grep -o '[0-9a-f-]\{36\}' "$OUT/ex.out" | head -1)
  for k in 1 2 3 4; do call v$k 2 "select public.finance_void_expense('$EXP', 'c8 race reason')" & done; wait
  chk "void race round $i: one winner" "$(succ v1 v2 v3 v4)" "1"
  chk "void round $i: exactly one reversal" "$(q -c "select count(*) from expenses where reverses_id = '$EXP'")" "1"
done

# 4. close the same finished month from 4 sessions: one winner, one log row for it; then reopen to leave the DB as found
LM=$(q -c "select (date_trunc('month', now()) - interval '1 month')::date")
BEFORE=$(q -c "select coalesce(closed_through::text, 'none') from finance_closes where company_id = t.u(101) order by seq desc limit 1"); BEFORE=${BEFORE:-none}
N0=$(q -c "select count(*) from finance_closes where company_id = t.u(101) and kind = 'close' and closed_through = ('$LM'::date + interval '1 month - 1 day')::date")
for k in 1 2 3 4; do call c$k 2 "select public.finance_close_month('$LM')" & done; wait
if [ "$BEFORE" = "none" ] || [ "$BEFORE" \< "$(q -c "select ('$LM'::date + interval '1 month - 1 day')::date")" ]; then
  chk "close race: one winner" "$(succ c1 c2 c3 c4)" "1"
  chk "close race: one new close row for that month" "$(( $(q -c "select count(*) from finance_closes where company_id = t.u(101) and kind = 'close' and closed_through = ('$LM'::date + interval '1 month - 1 day')::date") - N0 ))" "1"
  # an expense dated in the now-closed month is refused every time, even from parallel sessions
  for k in 1 2 3 4; do call e$k 2 "select public.finance_add_expense('$CAT', 1, '$LM'::date + 3, 'c8-closed', null, null, null, null, null)" & done; wait
  chk "closed month: parallel expenses all refused" "$(succ e1 e2 e3 e4)" "0"
  chk "closed month: no expense landed" "$(q -c "select count(*) from expenses where vendor = 'c8-closed'")" "0"
  call ro 2 "select public.finance_reopen('c8 cleanup after the race')"
else ok "close race skipped (a later month is already closed)"; fi

rm -rf "$OUT"; [ "$FAIL" = "0" ] && echo "all finance races passed" || { echo "FINANCE RACES FAILED"; exit 1; }
