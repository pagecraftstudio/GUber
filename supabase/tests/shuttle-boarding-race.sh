#!/usr/bin/env bash
# Shuttle S5a race: boarding. Real concurrent sessions, so it cannot be a SQL suite. DB prepared with migrations + 01 fixtures.
# Usage: DB=bus_sql ./shuttle-boarding-race.sh   (leaves its own fixtures behind; ids 94xx)
#   1. SCAN vs SCAN:      8 scanners, 8 different keys, ONE ticket -> exactly one boarded, 7 already_boarded, one boarding row.
#   2. SAME-KEY STORM:    8 identical scans -> all answer boarded (replays), one boarding row.
#   3. SCAN vs CANCEL:    the customer cancels a confirmed booking while staff scan its ticket (6 rounds). Either the scan wins (booking boarded, cancel says
#                         already_processed) or the cancel wins (booking cancelled, ticket void, seat released, scan says ticket_void). Never a cancelled booking with a boarded seat.
#   4. SCAN vs DEPART:    a scan races the departure (6 buses). Either it boards before (head count 1, boarding earlier than the departure) or it is refused after
#                         (booking swept to no_show, ticket void, head count 0). Never a boarding AFTER the departure.
#   5. FORCED LOCK ORDER: scan and walk-in boarding started while a transaction holds the day FOR UPDATE and then touches the runs (what shuttle_cancel_day does) must wait and answer.
#   6. STRANGER:          a customer pressing "scan" on a session another transaction has locked is refused at once (authorize BEFORE locking), it does not queue behind the lock.
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003; OPS=00000000-0000-4000-8000-000000000004; BKG=00000000-0000-4000-8000-000000000005
u() { printf '00000000-0000-4000-8000-%012d' "$1"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
sql() { $PSQL -q -At -d "$DB" "$@"; }
call() { # $1 jwt sub, $2 SQL expression returning jsonb; prints outcome|ok, or the sqlstate on error
  $PSQL -q -At -d "$DB" 2>&1 <<SQL | grep -oE 'RESULT [0-9A-Za-z_]+' | head -1 | cut -d' ' -f2
set role authenticated; select set_config('request.jwt.claim.sub','$1',false);
do \$\$ declare r jsonb; begin r := ($2); raise notice 'RESULT %', coalesce(r ->> 'outcome', r ->> 'status', 'ok'); exception when others then raise notice 'RESULT %', sqlstate; end \$\$;
SQL
}
clear_rl() { sql -c "delete from app_private.rate_limit_counters" >/dev/null; }
act() { call $MGR "public.shuttle_$1('$2'::uuid, '$3', '$4')"; }
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $((9421 + $1 - 1)))' order by created_at desc limit 1"; }
DAY=""; run() { sql -c "select id from public.shuttle_runs where day_id = '$DAY' and run_no = $1"; }
bk() { sql -c "select id from public.shuttle_bookings where request_key = '$1'"; }
st() { sql -c "select status from public.shuttle_bookings where request_key = '$1'"; }
seg() { sql -c "select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = '$(run $1)'"; }
drift() { sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = '$DAY')"; }
tdrift() { sql -c "select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = '$DAY')"; }
nbd() { sql -c "select count(*) from public.shuttle_boardings where booking_id = '$(bk $1)'"; }
cust() { u $((9461 + $1)); }
addconf() { # run_no from to seats key customer-n  -> a CONFIRMED booking with tickets (insert as requested, confirm through the real RPC)
  sql -c "insert into public.shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, request_key) values ('$A','$DAY','$(run $1)','$(u $((9481 + $6)))',$2,$3,$4,'$5')" >/dev/null
  call $BKG "public.shuttle_decide_booking('$(bk $5)'::uuid, 'confirm', 'k-$5')" >/dev/null; }
qr() { # customer-n booking-key -> the FIRST seat's fresh payload
  $PSQL -q -At -d "$DB" 2>/dev/null <<SQL | grep -m1 '^MALAKY:SHUTTLE:'
set role authenticated; select set_config('request.jwt.claim.sub','$(cust $1)',false);
select qr_payload from public.shuttle_my_ticket_qr('$(bk $2)'::uuid) order by ticket_index limit 1;
SQL
}
scan() { call $1 "public.shuttle_board_ticket('$(sess $2)'::uuid, '$3', '$4')"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
CAP=$(sql -c "select enforced::text from app_private.captcha_config")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
update app_private.captcha_config set enforced = false;
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9401)','$A','R94 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9410 + s)::text, 12, '0'))::uuid, '$A', '$(u 9401)', 'R94 stop ' || s, s, 'both' from generate_series(1, 4) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse) values ('$(u 9402)','$A','$(u 9401)','R94 shuttle','forward', true);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9420 + n)::text, 12, '0'))::uuid, '$A', 'R94-' || n, 6, 'active' from generate_series(1, 12) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9440 + n)::text, 12, '0'))::uuid, '$A', 'R94 driver ' || n, '+2010094' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 12) n;
insert into auth.users (id, email) select ('00000000-0000-4000-8000-' || lpad((9461 + n)::text, 12, '0'))::uuid, 'r94-' || n || '@test.dev' from generate_series(1, 14) n;
insert into customers (id, company_id, user_id, full_name, phone) select ('00000000-0000-4000-8000-' || lpad((9481 + n)::text, 12, '0'))::uuid, '$A', ('00000000-0000-4000-8000-' || lpad((9461 + n)::text, 12, '0'))::uuid, 'R94 cust ' || n, '+2010094' || lpad((5000 + n)::text, 4, '0') from generate_series(1, 14) n;
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9420 + $1)))','driver_id','$(u $((9440 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
ARR=""; for n in 1 2 3 4 5 6 7 8 9 10 11 12; do ARR="$ARR${ARR:+,}$(veh $n)"; done
[ "$(call $MGR "jsonb_build_object('status', public.shuttle_start_day('$(u 9402)'::uuid, $TODAY, jsonb_build_array($ARR), 'r94-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 12 buses" || { bad "setup: day"; exit 1; }
DAY=$(sql -c "select id from public.shuttle_operating_days where service_id = '$(u 9402)' and status = 'open'")
OUT=$(mktemp -d); clear_rl
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ "$(act open_loading $(sess $i) ready "r94-ol-$i")" = ok ] || bad "setup: open loading $i"; done

# ============================================================ 1. SCAN vs SCAN (bus 1)
addconf 1 0 2 1 r94-s1 1; T=$(qr 1 r94-s1); clear_rl
[ -n "$T" ] || bad "setup: no QR payload"
for n in 1 2 3 4 5 6 7 8; do ( case $((n % 2)) in 0) w=$MGR;; 1) w=$OPS;; esac; scan $w 1 "$T" "r94-s1-k-$n" > "$OUT/a$n" ) & done; wait
b=$(cat "$OUT"/a? | grep -c '^boarded$'); ab=$(cat "$OUT"/a? | grep -c '^already_boarded$'); o=$(cat "$OUT"/a? | grep -vc -e '^boarded$' -e '^already_boarded$')
[ "$b" = 1 ] && [ "$ab" = 7 ] && [ "$o" = 0 ] && [ "$(nbd r94-s1)" = 1 ] && [ "$(st r94-s1)" = boarded ] && ok "scan vs scan x8: 1 boarded, 7 already_boarded, one boarding row" || bad "scan storm: $(cat "$OUT"/a? | sort | uniq -c | tr '\n' ' ') rows=$(nbd r94-s1)"

# ============================================================ 2. SAME-KEY STORM (bus 2)
addconf 2 0 2 1 r94-s2 2; T=$(qr 2 r94-s2); clear_rl
for n in 1 2 3 4 5 6 7 8; do ( scan $OPS 2 "$T" "r94-s2-same-key" > "$OUT/k$n" ) & done; wait
[ "$(cat "$OUT"/k? | grep -c '^boarded$')" = 8 ] && [ "$(nbd r94-s2)" = 1 ] && ok "same-key scan x8: all answer boarded (replays), one boarding row" || bad "same-key storm: $(cat "$OUT"/k? | sort | uniq -c | tr '\n' ' ') rows=$(nbd r94-s2)"

# ============================================================ 3. SCAN vs CANCEL (buses 3..5, two rounds each = 6)
good=0; scanwon=0; cancelwon=0
for i in 3 4 5 3 4 5; do
  key="r94-sc-$i-$RANDOM"; addconf $i 0 2 1 "$key" $((i + 3)); T=$(qr $((i + 3)) "$key"); clear_rl
  ( scan $OPS $i "$T" "$key-scan" > "$OUT/x1" ) & ( sleep $(printf '0.%02d' $((RANDOM % 14))); call $(cust $((i + 3))) "public.shuttle_cancel_my_booking('$(bk $key)'::uuid, '$key-cancel')" > "$OUT/x2" ) & wait
  s=$(cat "$OUT/x1"); c=$(cat "$OUT/x2"); bs=$(st "$key"); tk=$(sql -c "select status from public.shuttle_tickets where booking_id = '$(bk $key)'")
  if [ "$s" = boarded ] && [ "$c" = already_processed ] && [ "$bs" = boarded ] && [ "$tk" = boarded ] && [ "$(nbd $key)" = 1 ]; then good=$((good + 1)); scanwon=$((scanwon + 1))
  elif [ "$s" = ticket_void ] && [ "$c" = cancelled ] && [ "$bs" = cancelled ] && [ "$tk" = void ] && [ "$(nbd $key)" = 0 ]; then good=$((good + 1)); cancelwon=$((cancelwon + 1))
  else echo "odd: scan=$s cancel=$c booking=$bs ticket=$tk rows=$(nbd $key)"; fi
done
printf 'scan vs cancel: %s scan first, %s cancel first\n' "$scanwon" "$cancelwon"
[ "$good" = 6 ] && [ "$(drift)" = 0 ] && [ "$(tdrift)" = 0 ] && ok "scan vs cancel x6: never a cancelled booking with a boarded seat, drift 0/0" || bad "scan vs cancel: $good/6 drift=$(drift)/$(tdrift)"

# ============================================================ 4. SCAN vs DEPART (buses 6..11)
good=0; boarded=0; refused=0
for i in 6 7 8 9 10 11; do
  key="r94-sd-$i"; addconf $i 0 2 1 "$key" $((i + 3)); T=$(qr $((i + 3)) "$key"); clear_rl
  ( scan $OPS $i "$T" "$key-scan" > "$OUT/y1" ) & ( sleep $(printf '0.%02d' $((RANDOM % 14))); act depart $(sess $i) loading "$key-dep" > "$OUT/y2" ) & wait
  s=$(cat "$OUT/y1"); bs=$(st "$key"); ob=$(sql -c "select onboard_at_departure from public.shuttle_legs where session_id = '$(sess $i)' and seq = 1")
  late=$(sql -c "select count(*) from public.shuttle_boardings bd join public.shuttle_legs l on l.session_id = bd.session_id and l.seq = 1 where bd.session_id = '$(sess $i)' and bd.boarded_at > l.departed_at")
  if [ "$s" = boarded ] && [ "$bs" = boarded ] && [ "$ob" = 1 ] && [ "$late" = 0 ]; then good=$((good + 1)); boarded=$((boarded + 1))
  elif { [ "$s" = ticket_void ] || [ "$s" = not_loading ]; } && [ "$bs" = no_show ] && [ "$ob" = 0 ] && [ "$(nbd $key)" = 0 ]; then good=$((good + 1)); refused=$((refused + 1))
  else echo "odd round $i: scan=$s booking=$bs onboard=$ob late=$late depart=$(cat $OUT/y2)"; fi
done
printf 'scan vs depart: %s boarded before, %s refused after\n' "$boarded" "$refused"
[ "$good" = 6 ] && [ "$(drift)" = 0 ] && [ "$(tdrift)" = 0 ] && ok "scan vs depart x6: boarded before the departure (counted) or refused after (no-show), never a boarding after it, drift 0/0" || bad "scan vs depart: $good/6"

# ============================================================ 5. FORCED LOCK ORDER (bus 12)
forced() {
  ( $PSQL -q -At -d "$DB" >"$OUT/f_tx1" 2>&1 <<SQL
begin; select 1 from public.shuttle_operating_days where id = '$DAY' for update; select pg_sleep(2);
update public.shuttle_runs set status = status where day_id = '$DAY'; commit;
SQL
  ) & sleep 0.7; local ans; ans=$(eval "$2"); wait
  if grep -qi 'deadlock' "$OUT/f_tx1"; then bad "forced $1: the day-holding transaction was the deadlock victim"; return; fi
  case "$ans" in 40P01|57014) bad "forced $1: $ans (lock-order bug)";; "") bad "forced $1: no answer";; *) ok "forced $1: waited for the day, answered '$ans', no deadlock";; esac
}
addconf 12 0 2 1 r94-fc 13; T=$(qr 13 r94-fc); clear_rl
forced scan 'scan $OPS 12 "$T" "r94-fc-scan"'
clear_rl; call $OPS "public.shuttle_add_walk_in('$(sess 12)'::uuid, 2, 1, 'r94-fc-w')" >/dev/null
WB=$(sql -c "select id from public.shuttle_bookings where request_key = 'r94-fc-w'")
clear_rl; forced walk-in-boarding 'call $OPS "public.shuttle_board_walk_in('"'"'$(sess 12)'"'"'::uuid, '"'"'$WB'"'"'::uuid, '"'"'r94-fc-wb'"'"')"'

# ============================================================ 6. STRANGER does not queue behind a locked session
( $PSQL -q -At -d "$DB" >"$OUT/lock_tx" 2>&1 <<SQL
begin; select 1 from public.shuttle_vehicle_sessions where id = '$(sess 12)' for update; select pg_sleep(3); commit;
SQL
) & sleep 0.6; clear_rl
t0=$(date +%s%N); r=$(call $(cust 1) "public.shuttle_board_ticket('$(sess 12)'::uuid, 'MALAKY:SHUTTLE:$(printf 'x%.0s' $(seq 1 30))', 'r94-stranger-key')"); t1=$(date +%s%N); wait
ms=$(( (t1 - t0) / 1000000 ))
[ "$r" = P0002 ] && [ "$ms" -lt 1800 ] && ok "a customer scanning a locked session is refused at once (${ms} ms, P0002): authorization comes before the lock" || bad "stranger: answer=$r after ${ms} ms (it queued behind the lock or got in)"

[ "$(drift)" = 0 ] && [ "$(tdrift)" = 0 ] && ok "after all scenarios: segment drift 0, ticket drift 0" || bad "drift left behind: $(drift)/$(tdrift)"
sql -c "update plan_entitlements set bool_value = $F where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')" >/dev/null
sql -c "update plan_entitlements set int_value = $M where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')" >/dev/null
sql -c "update app_private.captcha_config set enforced = $CAP" >/dev/null
rm -rf "$OUT"; clear_rl
[ $fail = 0 ] && echo "ALL PASS" || echo "FAILURES"; exit $fail
