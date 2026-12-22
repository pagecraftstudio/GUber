#!/usr/bin/env bash
# Phase 7: real parallel-session checks for the agent money engine. Needs a database that already ran the full SQL suites (fixtures),
# i.e. run after `tests/run-all-local.sh` or /tmp/runall.sh. Usage: DB=bus_sql PGHOST=/tmp PGPORT=5433 PGUSER=postgres tests/concurrency/agents-concurrency.sh
# Each race starts two or more psql sessions at the same moment against committed data. It exits non-zero if any invariant breaks.
set -uo pipefail
DB="${DB:-bus_sql}"; ROUNDS="${ROUNDS:-12}"; OUT="$(mktemp -d)"; DAYB=$((1000 + RANDOM % 8000)); BASE=$((200000000 + (RANDOM * 32768 + RANDOM) % 1000000 * 100)); FAIL=0
q() { psql -X -q -At -d "$DB" "$@"; }
ok() { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; FAIL=1; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }

q <<'SQL' >/dev/null
select t.as_admin();
delete from t.results where name like 'c7:%';
insert into auth.users (id, email) values (t.u(127001), 'c7a@test.dev'), (t.u(127002), 'c7b@test.dev') on conflict do nothing;
insert into routes (id, company_id, name, origin_name, destination_name) values (t.u(127001), t.u(101), 'C7 route', 'X', 'Y') on conflict do nothing;
SQL
q <<'SQL' >/dev/null
create table if not exists t.c7 (k text primary key, v uuid);
grant usage on schema t to authenticated; grant all on t.c7 to authenticated;
truncate t.c7;
select t.as_user(t.u(1));
insert into t.c7 values ('a', public.admin_create_agent('C7 A', 'c7a@test.dev')), ('b', public.admin_create_agent('C7 B', 'c7b@test.dev'));
select public.admin_set_agent_status(v, 'active') from t.c7;
select t.as_user(t.u(127001)); insert into t.c7 values ('abr', public.agent_save_branch((select v from t.c7 where k='a'), null, 'Tama', null, null, null, null, 'active'));
select t.as_user(t.u(127002)); insert into t.c7 values ('bbr', public.agent_save_branch((select v from t.c7 where k='b'), null, 'Tama', null, null, null, null, 'active'));
select t.as_user(t.u(1));
insert into t.c7 values ('ga', public.admin_propose_agreement((select v from t.c7 where k='a'), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'weekly')),
                        ('gb', public.admin_propose_agreement((select v from t.c7 where k='b'), t.u(101), 0.05, 0.02, 0.10, array['cash','prepaid'], 'weekly'));
select t.as_user(t.u(2));
select public.company_respond_agreement(v, true) from t.c7 where k in ('ga','gb');
select public.company_set_agreement_routes(v, array[t.u(127001)]) from t.c7 where k in ('ga','gb');
select t.as_user(t.u(1));
select public.admin_wallet_topup((select v from t.c7 where k='a'), t.u(101), 100, 'BANK-C7A-' || extract(epoch from clock_timestamp())::bigint, 'c7-topup-a-' || extract(epoch from clock_timestamp())::bigint);
SQL
grant_ok=$(q -c "select count(*) from t.c7"); chk "fixtures" "$grant_ok" "6"
A=$(q -c "select v from t.c7 where k='a'"); B=$(q -c "select v from t.c7 where k='b'"); ABR=$(q -c "select v from t.c7 where k='abr'"); BBR=$(q -c "select v from t.c7 where k='bbr'")
trip() { q -c "select t.as_admin(); insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, price, capacity, status) values (t.u($1), t.u(101), t.u(127001), t.u(225), t.u(234), date_trunc('day', now()) + interval '$(($2 - 400 + DAYB)) day 10 hours', date_trunc('day', now()) + interval '$(($2 - 400 + DAYB)) day 11 hours', 100, $3, 'scheduled')" >/dev/null; }
call() { # call <label> <user-n> <sql>
  psql -X -q -At -d "$DB" -c "select t.as_user(t.u($2))" -c "$3" >"$OUT/$1.out" 2>"$OUT/$1.err"; }

# 1. last seat: two agents, one seat, same moment, repeated
won=0; lost=0
for i in $(seq 1 "$ROUNDS"); do
  trip $((BASE+i)) $((400+i)) 1
  call r1a 127001 "select public.agent_create_booking_request('$A','$ABR',t.u($((BASE+i))),'Sara','+2010034${i}001',1,'cash','c7-race1-a-$BASE-$i')" &
  call r1b 127002 "select public.agent_create_booking_request('$B','$BBR',t.u($((BASE+i))),'Ali','+2010035${i}002',1,'cash','c7-race1-b-$BASE-$i')" &
  wait
  n=$(grep -l "request_id" "$OUT/r1a.out" "$OUT/r1b.out" 2>/dev/null | wc -l)
  [ "$n" = "1" ] && won=$((won+1)) || lost=$((lost+1))
  s=$(q -c "select seats_booked from trips where id = t.u($((BASE+i)))")
  [ "$s" = "1" ] || bad "last seat round $i seats_booked=$s"
done
chk "last seat: exactly one winner in every round ($ROUNDS rounds)" "$won" "$ROUNDS"

# 2. same idempotency key, parallel: one request only
trip $((BASE+200)) 450 5
KEY="c7-same-key-$RANDOM"
for k in 1 2 3; do call r2$k 127001 "select public.agent_create_booking_request('$A','$ABR',t.u($((BASE+200))),'Sara','+201003450001',2,'cash','$KEY')" & done; wait
chk "same key in parallel: one request row" "$(q -c "select count(*) from agent_booking_requests where agent_id='$A' and idempotency_key='$KEY'")" "1"
chk "same key in parallel: seats held once" "$(q -c "select seats_booked from trips where id = t.u($((BASE+200)))")" "2"

# 3. wallet: balance 100, two prepaid sales of 100 on different trips at once -> one succeeds
trip $((BASE+301)) 460 5; trip $((BASE+302)) 461 5
call r3a 127001 "select public.agent_create_booking_request('$A','$ABR',t.u($((BASE+301))),'Sara','+201003450003',1,'prepaid','c7-wallet-a-$RANDOM')" &
call r3b 127001 "select public.agent_create_booking_request('$A','$ABR',t.u($((BASE+302))),'Sara','+201003450004',1,'prepaid','c7-wallet-b-$RANDOM')" &
wait
chk "wallet: only one of two 100 EGP reservations succeeds" "$(grep -l request_id "$OUT/r3a.out" "$OUT/r3b.out" 2>/dev/null | wc -l)" "1"
chk "wallet: never negative, reserved <= funded" "$(q -c "select (available_balance >= 0 and reserved_balance >= 0 and available_balance + reserved_balance = 100)::text from agent_wallet_accounts where agent_id='$A' and company_id=t.u(101)")" "true"

# 4. company approve vs reject at the same moment: one decision wins, seats consistent
trip $((BASE+400)) 470 5
mk() { psql -X -q -At -d "$DB" -c "select t.as_user(t.u(127002))" -c "select (public.agent_create_booking_request('$B','$BBR',t.u($1),'Z','$2',1,'cash','c7-$1-$RANDOM')->>'request_id')" | tail -1; }
RID=$(mk $((BASE+400)) +201003450005)
call r4a 2 "select public.company_decide_agent_booking('$RID', true, null)" &
call r4b 3 "select public.company_decide_agent_booking('$RID', false, 'no')" &
wait
chk "decision race: request ends decided exactly one way" "$(q -c "select status in ('approved_awaiting_payment','rejected')::text from agent_booking_requests where id='$RID'")" "true"
st=$(q -c "select status from agent_booking_requests where id='$RID'"); exp=$([ "$st" = rejected ] && echo 0 || echo 1)
chk "decision race: seats match the outcome ($st)" "$(q -c "select seats_booked from trips where id = t.u($((BASE+400)))")" "$exp"

# 5. refund approved twice at the same moment: refunded once, seats freed once
trip $((BASE+500)) 480 5
RID5=$(mk $((BASE+500)) +201003450006)
q -c "select t.as_user(t.u(2)); select public.company_decide_agent_booking('$RID5', true, null)" >/dev/null
q -c "select t.as_user(t.u(127002)); select public.agent_record_cash_collection('$RID5', 'RCPT-C7')" >/dev/null
FID=$(psql -X -q -At -d "$DB" -c "select t.as_user(t.u(127002))" -c "select (public.agent_create_refund_request('$RID5','c7')->>'refund_id')" | tail -1)
call r5a 2 "select public.company_decide_agent_refund('$FID', true, 'a')" &
call r5b 3 "select public.company_decide_agent_refund('$FID', true, 'b')" &
wait
chk "refund race: exactly one approval succeeds" "$(grep -l completed "$OUT/r5a.out" "$OUT/r5b.out" 2>/dev/null | wc -l)" "1"
chk "refund race: seats freed once" "$(q -c "select seats_booked from trips where id = t.u($((BASE+500)))")" "0"
chk "refund race: payment refunded once" "$(q -c "select count(*) from agent_payment_records where request_id='$RID5' and status='refunded'")" "1"

# global invariant: seats_booked equals live agent bookings on every trip this script touched
chk "invariant: seats_booked = pending+confirmed seats on all C7 trips" "$(q -c "select count(*) from trips tr where tr.id::text >= '00000000-0000-4000-8000-000200000000' and tr.route_id = t.u(127001) and tr.seats_booked <> coalesce((select sum(b.seats_count) from bookings b where b.trip_id = tr.id and b.status in ('pending','confirmed')), 0)")" "0"
rm -rf "$OUT"
[ "$FAIL" = 0 ] && echo "ALL CONCURRENCY CHECKS PASSED" || { echo "CONCURRENCY CHECKS FAILED"; exit 1; }
