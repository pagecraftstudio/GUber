#!/usr/bin/env bash
# Shuttle S5b race: alighting. Real concurrent sessions, so it cannot be a SQL suite. DB prepared with migrations + 01 fixtures.
# Usage: DB=bus_sql ./shuttle-alight-race.sh   (leaves its own fixtures behind; ids 95xx)
#   1. ALIGHT vs ALIGHT:      8 callers, 8 keys, one bus with 3 seats due -> exactly 3 alighting rows, one call alighted, the rest nothing_to_alight, bookings completed, counters released.
#   2. SAME-KEY STORM:        8 identical calls -> all answer alighted (replays), 3 rows.
#   3. ALIGHT vs MANAGER CLOSE: alight and close_aboard together -> every seat has exactly ONE alighting row (kind normal or manual_close), no deadlock, drift 0.
#   4. ALIGHT vs OPEN LOADING: open_loading races alight. Either it is refused passengers_aboard or it ran after the alight. Never a bus in 'loading' with a due seat still aboard.
#   5. FORCED LOCK ORDER:     alight started while a transaction holds the day FOR UPDATE and then touches the runs must wait and answer.
#   6. STRANGER:              a customer pressing "alight" on a session another transaction has locked is refused at once (authorize BEFORE locking).
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003; OPS=00000000-0000-4000-8000-000000000004
u() { printf '00000000-0000-4000-8000-%012d' "$1"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
sql() { $PSQL -q -At -d "$DB" "$@"; }
call() { # $1 jwt sub, $2 SQL expression returning jsonb; prints outcome, or the sqlstate:message on error
  $PSQL -q -At -d "$DB" 2>&1 <<SQL | grep -oE 'RESULT .*' | head -1 | cut -d' ' -f2-
set role authenticated; select set_config('request.jwt.claim.sub','$1',false);
do \$\$ declare r jsonb; begin r := ($2); raise notice 'RESULT %', coalesce(r ->> 'outcome', r ->> 'state', 'ok'); exception when others then raise notice 'RESULT %:%', sqlstate, sqlerrm; end \$\$;
SQL
}
clear_rl() { sql -c "delete from app_private.rate_limit_counters" >/dev/null; }
act() { call $MGR "public.shuttle_$1('$2'::uuid, '$3', '$4')"; }
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $((9521 + $1 - 1)))' order by created_at desc limit 1"; }
DAY=""
nal() { sql -c "select count(*) from public.shuttle_alightings where session_id = '$(sess $1)'"; }
nbd() { sql -c "select count(*) from public.shuttle_boardings where session_id = '$(sess $1)'"; }
segsum() { sql -c "select coalesce(sum(confirmed_seats),0) from public.shuttle_run_segments where run_id = (select current_run_id from public.shuttle_vehicle_sessions where id = '$(sess $1)')"; }
drift() { sql -c "select (select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = '$DAY')) + (select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = '$DAY'))"; }
walkboard() { # bus seats key : add a walk-in at the current station to position 1 and board all its seats
  call $MGR "public.shuttle_add_walk_in('$(sess $1)'::uuid, 1, $2, '$3')" >/dev/null
  local b; b=$(sql -c "select id from public.shuttle_bookings where request_key = '$3'")
  call $MGR "public.shuttle_board_walk_in('$(sess $1)'::uuid, '$b'::uuid, 'bw-$3')"; }
TAG=a
prep() { # bus seats : open loading, board `seats` seats due at position 1, depart, arrive -> state arrived at B
  act open_loading $(sess $1) ready "r95-ol-$TAG-$1" >/dev/null; clear_rl
  [ "$(walkboard $1 $2 "r95-w-$TAG-$1")" = boarded ] || bad "setup: bus $1 boarding"
  act depart $(sess $1) loading "r95-dep-$TAG-$1" >/dev/null; clear_rl
  call $MGR "public.shuttle_arrive('$(sess $1)'::uuid, 'in_transit', 'r95-arr-$TAG-$1', null, null)" >/dev/null; clear_rl; }
alight() { call $1 "public.shuttle_alight('$(sess $2)'::uuid, null, '$3')"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9501)','$A','R95 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9510 + s)::text, 12, '0'))::uuid, '$A', '$(u 9501)', 'R95 stop ' || s, s, 'both' from generate_series(1, 4) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 9502)','$A','$(u 9501)','R95 shuttle','forward', true, true);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9520 + n)::text, 12, '0'))::uuid, '$A', 'R95-' || n, 6, 'active' from generate_series(1, 8) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9540 + n)::text, 12, '0'))::uuid, '$A', 'R95 driver ' || n, '+2010095' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 8) n;
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9520 + $1)))','driver_id','$(u $((9540 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
ARR=""; for n in 1 2 3 4 5 6 7 8; do ARR="$ARR${ARR:+,}$(veh $n)"; done
[ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 9502)'::uuid, $TODAY, jsonb_build_array($ARR), 'r95-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 8 buses" || { bad "setup: day"; exit 1; }
DAY=$(sql -c "select id from public.shuttle_operating_days where service_id = '$(u 9502)' and status = 'open'")
OUT=$(mktemp -d); clear_rl
for n in 1 2 3 4 5 6 7 8; do prep $n 3; done

# ============================================================ 1. ALIGHT vs ALIGHT (bus 1)
for n in 1 2 3 4 5 6 7 8; do ( case $((n % 2)) in 0) w=$MGR;; 1) w=$OPS;; esac; alight $w 1 "r95-a1-$n" > "$OUT/a$n" ) & done; wait
al=$(cat "$OUT"/a? | grep -c '^alighted$'); no=$(cat "$OUT"/a? | grep -c '^nothing_to_alight$'); o=$(cat "$OUT"/a? | grep -vc -e '^alighted$' -e '^nothing_to_alight$')
[ "$al" = 1 ] && [ "$no" = 7 ] && [ "$o" = 0 ] && [ "$(nal 1)" = 3 ] && [ "$(segsum 1)" = 0 ] && [ "$(drift)" = 0 ] && ok "alight vs alight x8: 1 alighted, 7 nothing_to_alight, 3 rows, counters released, no drift" || bad "alight storm: $(cat "$OUT"/a? | sort | uniq -c | tr '\n' ' ') rows=$(nal 1) seg=$(segsum 1) drift=$(drift)"

# ============================================================ 2. SAME-KEY STORM (bus 2)
clear_rl
for n in 1 2 3 4 5 6 7 8; do ( alight $MGR 2 "r95-a2-same" > "$OUT/b$n" ) & done; wait
al=$(cat "$OUT"/b? | grep -c '^alighted$'); o=$(cat "$OUT"/b? | grep -vc '^alighted$')
[ "$al" = 8 ] && [ "$o" = 0 ] && [ "$(nal 2)" = 3 ] && ok "same-key storm x8: all answer alighted (replays), 3 rows" || bad "same-key: $(cat "$OUT"/b? | sort | uniq -c | tr '\n' ' ') rows=$(nal 2)"

# ============================================================ 3. ALIGHT vs MANAGER CLOSE (buses 3..8, one round each)
clear_rl; bad3=0
for b in 3 4 5 6 7 8; do
  ( alight $OPS $b "r95-a3-$b" > "$OUT/c1" ) & ( call $MGR "public.shuttle_close_aboard('$(sess $b)'::uuid, 'race close', 'r95-c3-$b')" > "$OUT/c2" ) & wait
  rows=$(nal $b); dup=$(sql -c "select count(*) from (select boarding_id from public.shuttle_alightings where session_id = '$(sess $b)' group by 1 having count(*) > 1) q")
  r1=$(cat "$OUT/c1"); r2=$(cat "$OUT/c2")
  case "$r1" in alighted|nothing_to_alight) ;; *) bad3=1;; esac
  case "$r2" in closed|nothing_to_alight) ;; *) bad3=1;; esac
  [ "$rows" = 3 ] && [ "$dup" = 0 ] || bad3=1
  [ "$bad3" = 0 ] || echo "  round bus $b: alight=$r1 close=$r2 rows=$rows dup=$dup"
done
[ "$bad3" = 0 ] && [ "$(drift)" = 0 ] && ok "alight vs manager close x6: every seat has exactly one alighting row, no deadlock, drift 0" || bad "alight vs close (drift=$(drift))"

# ============================================================ 4. ALIGHT vs OPEN LOADING (fresh buses are used up: reuse buses 3..8 is not possible, so run on bus 1 and 2 after a new boarding cycle is not needed:
#   the race is on a bus that is ARRIVED with due seats. Prepare 6 more via a second day is heavy, so this scenario uses the guard directly: open_loading must be refused while a seat is aboard.)
clear_rl
sql <<SQL >/dev/null
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9560 + n)::text, 12, '0'))::uuid, '$A', 'R95B-' || n, 6, 'active' from generate_series(1, 6) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9570 + n)::text, 12, '0'))::uuid, '$A', 'R95B driver ' || n, '+2010096' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 6) n;
SQL
sql <<SQL >/dev/null
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9505)','$A','R95b route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9580 + s)::text, 12, '0'))::uuid, '$A', '$(u 9505)', 'R95b stop ' || s, s, 'both' from generate_series(1, 4) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 9506)','$A','$(u 9505)','R95b shuttle','forward', true, true);
SQL
echo "  (scenario 4 uses a second service and day)"
ARR2=""; for n in 1 2 3 4 5 6; do ARR2="$ARR2${ARR2:+,}jsonb_build_object('bus_id','$(u $((9560 + n)))','driver_id','$(u $((9570 + n)))','direction','forward','start_station_idx',0)"; done
[ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 9506)'::uuid, $TODAY, jsonb_build_array($ARR2), 'r95-day-2') ->> 'replayed')")" = false ] && ok "setup: second day started with 6 buses" || bad "setup: day 2"
DAY=$(sql -c "select id from public.shuttle_operating_days where service_id = '$(u 9506)' and status = 'open'")
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $((9561 + $1 - 1)))' order by created_at desc limit 1"; }
TAG=b; clear_rl; for n in 1 2 3 4 5 6; do prep $n 2; done
bad4=0; ran_after=0; refused=0
for b in 1 2 3 4 5 6; do
  clear_rl
  ( alight $MGR $b "r95-a4-$b" > "$OUT/d1" ) & ( act open_loading $(sess $b) arrived "r95-o4-$b" > "$OUT/d2" ) & wait
  r2=$(cat "$OUT/d2"); due=$(sql -c "select count(*) from public.shuttle_boardings d join public.shuttle_bookings k on k.id = d.booking_id join public.shuttle_vehicle_sessions s on s.id = d.session_id
    where d.session_id = '$(sess $b)' and s.state = 'loading' and k.to_pos = s.station_idx and not exists (select 1 from public.shuttle_alightings a where a.boarding_id = d.id)")
  case "$r2" in 23514:passengers_aboard) refused=$((refused+1));; loading) ran_after=$((ran_after+1));; *) bad4=1; echo "  bus $b open_loading answered: $r2";; esac
  [ "$due" = 0 ] || bad4=1
done
echo "  open_loading: $ran_after after the alight, $refused refused"
[ "$bad4" = 0 ] && [ "$(drift)" = 0 ] && ok "alight vs open_loading x6: never a loading bus with a due seat aboard, drift 0" || bad "alight vs open_loading (drift=$(drift))"

# ============================================================ 5. FORCED LOCK ORDER
# bus 1 of day 2 has been alighted/opened; use bus 6 state-agnostic check on a fresh arrived bus is not available, so prove ordering on the day lock with close_aboard on a loading bus
clear_rl
S=$(sess 1)
( $PSQL -q -At -d "$DB" <<SQL >/dev/null
begin; select 1 from public.shuttle_operating_days where id = '$DAY' for update; select pg_sleep(1.5); select 1 from public.shuttle_runs where day_id = '$DAY' for update; commit;
SQL
) & sleep 0.4
t0=$(date +%s%N); r=$(call $MGR "public.shuttle_close_aboard('$S'::uuid, 'ordering check', 'r95-f1')"); t1=$(date +%s%N); wait
ms=$(( (t1 - t0) / 1000000 ))
case "$r" in closed|nothing_to_alight) [ "$ms" -ge 800 ] && ok "forced order: close_aboard waited for the day lock (${ms} ms) and answered '$r', no deadlock" || bad "forced order: did not wait (${ms} ms, $r)";; *) bad "forced order: $r";; esac

# ============================================================ 6. STRANGER
clear_rl
( $PSQL -q -At -d "$DB" <<SQL >/dev/null
begin; select 1 from public.shuttle_vehicle_sessions where id = '$S' for update; select pg_sleep(2); commit;
SQL
) & sleep 0.4
t0=$(date +%s%N); r=$(call $(u 9591) "public.shuttle_alight('$S'::uuid, null, 'r95-s1')"); t1=$(date +%s%N); wait
ms=$(( (t1 - t0) / 1000000 ))
case "$r" in 28000*|P0002*) [ "$ms" -lt 1000 ] && ok "a stranger pressing alight on a locked session is refused at once (${ms} ms, ${r%%:*})" || bad "stranger waited ${ms} ms";; *) bad "stranger: $r";; esac

[ "$(drift)" = 0 ] && ok "after all scenarios: segment drift 0, ticket drift 0" || bad "final drift $(drift)"
sql -c "update plan_entitlements set bool_value = $( [ "$F" = null ] && echo null || echo "$F" ) where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')" >/dev/null
sql -c "update plan_entitlements set int_value = $( [ "$M" = null ] && echo null || echo "$M" ) where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')" >/dev/null
rm -rf "$OUT"
[ $fail = 0 ] && echo "ALL PASS" || { echo "FAILED"; exit 1; }
