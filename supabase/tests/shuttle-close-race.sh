#!/usr/bin/env bash
# Shuttle S8b race: concurrent close / reconcile / void. Real concurrent sessions. DB prepared with migrations + 01 fixtures. Leaves fixtures behind (ids 97xxx).
#   1. TWO CLOSES:        same open day, manager + operations -> one 'closed', one 'already_closed'; exactly one day.closed event.
#   2. TWO RECONCILES:    same closed day, same exact declaration -> one 'reconciled', one 'already_reconciled'; exactly one reconciliation row and one line.
#   3. RECONCILE vs VOID: a void of the only payment races the reconcile -> reconciled/23514 (reconcile first) or declaration_mismatch/voided (void first).
#                         Never both; if reconciled, the stored line equals the ledger net and the ledger has no void row.
#   4. END vs CLOSE:      end_session of the last live bus races close_day -> end is always completed; close is closed (end first) or blocked (close first), never closed over a live bus.
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003; OPS=00000000-0000-4000-8000-000000000004
u() { printf '00000000-0000-4000-8000-%012d' "$1"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
sql() { $PSQL -q -At -d "$DB" "$@"; }
call() { # $1 jwt sub, $2 SQL expression returning jsonb; prints outcome | state, or sqlstate on error
  $PSQL -q -At -d "$DB" 2>&1 <<SQL | grep -oE 'RESULT .*' | head -1 | cut -d' ' -f2-
set role authenticated; select set_config('request.jwt.claim.sub','$1',false);
do \$\$ declare r jsonb; begin r := ($2); raise notice 'RESULT %', coalesce(r ->> 'outcome', r ->> 'state', 'ok'); exception when others then raise notice 'RESULT %', sqlstate; end \$\$;
SQL
}
clear_rl() { sql -c "delete from app_private.rate_limit_counters" >/dev/null; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"

# plan caps: earlier suites leave the company near its limits, so lift them for this run and restore after
KEYS="max_shuttle_vehicles max_buses max_drivers max_routes"
F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
declare -A SAVED; for key in $KEYS; do SAVED[$key]=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='$key' and plan_id=(select id from plans where code='professional')"); done
sql -c "update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')" >/dev/null
for key in $KEYS; do sql -c "update plan_entitlements set int_value = 400 where key='$key' and plan_id=(select id from plans where code='professional')" >/dev/null; done

# one fixture set per scenario k (1..4): route 97k01, stops 97k1(1..3), service 97k02, bus 97k21, driver 97k41, fares A>B 10
for k in 1 2 3 4; do
  sql <<SQL >/dev/null
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 97${k}01)','$A','R97$k route','a','c');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((97${k}10 + s)::text, 12, '0'))::uuid, '$A', '$(u 97${k}01)', 'R97$k stop ' || s, s, 'both' from generate_series(1, 3) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 97${k}02)','$A','$(u 97${k}01)','R97$k shuttle','forward', true, true);
insert into shuttle_fares (company_id, service_id, from_stop_id, to_stop_id, price) values ('$A','$(u 97${k}02)','$(u 97${k}11)','$(u 97${k}12)',10);
insert into buses (id, company_id, plate_number, capacity, status) values ('$(u 97${k}21)','$A','R97$k-1', 4, 'active');
insert into drivers (id, company_id, full_name, phone, status) values ('$(u 97${k}41)','$A','R97$k driver','+20100097${k}041','active');
SQL
  [ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 97${k}02)'::uuid, $TODAY, jsonb_build_array(jsonb_build_object('bus_id','$(u 97${k}21)','driver_id','$(u 97${k}41)','direction','forward','start_station_idx',0)), 'r97-day-$k') ->> 'replayed')")" = false ] && ok "setup $k: day started" || bad "setup $k: day start"
  clear_rl
done
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u 97${1}21)' order by created_at desc limit 1"; }
day() { sql -c "select id from public.shuttle_operating_days where service_id = '$(u 97${1}02)' and status <> 'cancelled'"; }
# drive a scenario's bus: loading, a walk-in A>B (fare 10) boarded, depart, arrive at B, close the passengers; with $2 = end the session too
drive() {
  local k=$1 S; S=$(sess $k)
  call $MGR "public.shuttle_open_loading('$S'::uuid, 'ready', 'r97-ol-$k')" >/dev/null; clear_rl
  if [ "${2:-}" != "empty" ]; then
    call $MGR "public.shuttle_add_walk_in('$S'::uuid, 1, 1, 'r97-wi-$k')" >/dev/null; clear_rl
    call $MGR "public.shuttle_board_walk_in('$S'::uuid, '$(sql -c "select id from shuttle_bookings where request_key = 'r97-wi-$k'")'::uuid, 'r97-bd-$k')" >/dev/null; clear_rl
    call $MGR "public.shuttle_depart('$S'::uuid, 'loading', 'r97-dp-$k')" >/dev/null; clear_rl
    call $MGR "public.shuttle_arrive('$S'::uuid, 'in_transit', 'r97-ar-$k')" >/dev/null; clear_rl
    call $MGR "public.shuttle_close_aboard('$S'::uuid, 'end of run', 'r97-ca-$k')" >/dev/null; clear_rl
  fi
}

# 1. two closes
drive 1; S1=$(sess 1); call $MGR "public.shuttle_end_session('$S1'::uuid, 'arrived', 'r97-end-1')" >/dev/null; clear_rl
D1=$(day 1)
( call $MGR "public.shuttle_close_day('$D1'::uuid)" > /tmp/r97.1a ) &
( call $OPS "public.shuttle_close_day('$D1'::uuid)" > /tmp/r97.1b ) & wait
res=$(cat /tmp/r97.1a /tmp/r97.1b | sort | tr '\n' ' ')
[ "$res" = "already_closed closed " ] && ok "two closes: one closed, one already_closed" || bad "two closes: $res"
[ "$(sql -c "select count(*) from shuttle_events where day_id = '$D1' and kind = 'day.closed'")" = 1 ] && ok "exactly one day.closed event" || bad "day.closed events"
[ "$(sql -c "select status from shuttle_operating_days where id = '$D1'")" = closed ] && ok "the day is closed" || bad "day status"
clear_rl

# 2. two reconciles with the same exact declaration (the manager collected 10 cash)
drive 2; S2=$(sess 2); call $MGR "public.shuttle_end_session('$S2'::uuid, 'arrived', 'r97-end-2')" >/dev/null; clear_rl
D2=$(day 2); BK2=$(sql -c "select id from shuttle_bookings where request_key = 'r97-wi-2'")
call $MGR "public.shuttle_collect_payment('$BK2'::uuid, 10, 'cash', 'r97-pay-2')" >/dev/null; clear_rl
call $MGR "public.shuttle_close_day('$D2'::uuid)" >/dev/null; clear_rl
DECL="jsonb_build_array(jsonb_build_object('collector_id','$MGR','method','cash','amount',10))"
( call $MGR "public.shuttle_reconcile_day('$D2'::uuid, $DECL, null)" > /tmp/r97.2a ) &
( call $MGR "public.shuttle_reconcile_day('$D2'::uuid, $DECL, null)" > /tmp/r97.2b ) & wait
res=$(cat /tmp/r97.2a /tmp/r97.2b | sort | tr '\n' ' ')
[ "$res" = "already_reconciled reconciled " ] && ok "two reconciles: one reconciled, one already_reconciled" || bad "two reconciles: $res"
[ "$(sql -c "select count(*) from shuttle_reconciliations where day_id = '$D2'")/$(sql -c "select count(*) from shuttle_reconciliation_lines l join shuttle_reconciliations r on r.id = l.reconciliation_id where r.day_id = '$D2'")" = "1/1" ] && ok "one reconciliation, one line" || bad "reconciliation rows"
clear_rl

# 3. reconcile vs void of the only payment
drive 3; S3=$(sess 3); call $MGR "public.shuttle_end_session('$S3'::uuid, 'arrived', 'r97-end-3')" >/dev/null; clear_rl
D3=$(day 3); BK3=$(sql -c "select id from shuttle_bookings where request_key = 'r97-wi-3'")
call $MGR "public.shuttle_collect_payment('$BK3'::uuid, 10, 'cash', 'r97-pay-3')" >/dev/null; clear_rl
call $MGR "public.shuttle_close_day('$D3'::uuid)" >/dev/null; clear_rl
P3=$(sql -c "select id from shuttle_payments where idempotency_key = 'r97-pay-3'")
( call $MGR "public.shuttle_reconcile_day('$D3'::uuid, $DECL, null)" > /tmp/r97.3a ) &
( call $MGR "public.shuttle_void_payment('$P3'::uuid, 'race void', 'r97-void-3')" > /tmp/r97.3b ) & wait
res="$(cat /tmp/r97.3a)/$(cat /tmp/r97.3b)"
case "$res" in
  reconciled/23514) ok "reconcile first: reconciled, the void was refused ($res)";;
  declaration_mismatch/voided) ok "void first: reconcile saw the new ledger and refused ($res)";;
  *) bad "reconcile vs void: $res";;
esac
if [ "$(sql -c "select status from shuttle_operating_days where id = '$D3'")" = reconciled ]; then
  [ "$(sql -c "select count(*) from shuttle_payments where booking_id = '$BK3' and kind = 'void'")" = 0 ] && ok "reconciled day has no void behind it" || bad "a void slipped in after reconcile"
  [ "$(sql -c "select coalesce(sum(l.expected),0) from shuttle_reconciliation_lines l join shuttle_reconciliations r on r.id = l.reconciliation_id where r.day_id = '$D3'")" = "10.00" ] && ok "stored line equals the ledger net" || bad "stored line differs from the ledger"
else
  [ "$(sql -c "select count(*) from shuttle_reconciliations where day_id = '$D3'")" = 0 ] && ok "no reconciliation was written when the void won" || bad "reconciliation written anyway"
fi
clear_rl

# 4. end the last live bus while the day is being closed
drive 4; S4=$(sess 4); D4=$(day 4)
( call $MGR "public.shuttle_end_session('$S4'::uuid, 'arrived', 'r97-end-4')" > /tmp/r97.4a ) &
( call $MGR "public.shuttle_close_day('$D4'::uuid)" > /tmp/r97.4b ) & wait
res="$(cat /tmp/r97.4a)/$(cat /tmp/r97.4b)"
case "$res" in
  completed/closed|completed/blocked) ok "end vs close: $res";;
  *) bad "end vs close: $res";;
esac
if [ "$(sql -c "select status from shuttle_operating_days where id = '$D4'")" = closed ]; then
  [ "$(sql -c "select count(*) from shuttle_vehicle_sessions where day_id = '$D4' and state <> 'completed'")" = 0 ] && ok "a closed day has no live bus" || bad "closed over a live bus"
else
  [ "$(sql -c "select status from shuttle_operating_days where id = '$D4'")" = open ] && ok "blocked close left the day open" || bad "day status after blocked close"
fi
[ "$(sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select r.id from shuttle_runs r where r.day_id in ('$D1','$D2','$D3','$D4'))")" = 0 ] && ok "no counter drift at the end" || bad "counter drift"

sql -c "update plan_entitlements set bool_value = $( [ "$F" = null ] && echo null || echo "$F" ) where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')" >/dev/null
for key in $KEYS; do v=${SAVED[$key]}; sql -c "update plan_entitlements set int_value = $( [ "$v" = null ] && echo null || echo "$v" ) where key='$key' and plan_id=(select id from plans where code='professional')" >/dev/null; done
[ $fail = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit $fail
