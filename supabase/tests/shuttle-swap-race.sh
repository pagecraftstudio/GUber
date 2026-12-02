#!/usr/bin/env bash
# Shuttle S7b race: concurrent vehicle swaps against everything that touches a session. Real concurrent sessions. DB prepared with migrations + 01 fixtures. Leaves its own fixtures behind (ids 98xx).
#   1. TWO SWAPS, ONE SPARE BUS:      two different sessions sent to the same free bus at once -> exactly one replaced, the other refused by the database (never two live sessions on a bus).
#   2. TWO MANAGERS, ONE SESSION:     the same session swapped to two different spare buses with two keys -> exactly one replaced, the other already_replaced; the run has ONE live carrier.
#   3. SWAP vs WALK-INS (capacity):   4 one-seat walk-ins and a swap to a 3-seat bus at once -> whatever the order: no drift, no segment over its capacity, exactly one live carrier.
#   4. SWAP vs DEPART:                the same session swapped and departed at once -> exactly one wins (replaced + stale state, or departed + swap refused), never both.
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003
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
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $1)' order by created_at desc limit 1"; }
run_of() { sql -c "select id from public.shuttle_runs where session_id = '$(sess $1)' order by run_no limit 1"; }
drift() { sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select r.id from shuttle_runs r join shuttle_operating_days od on od.id = r.day_id where od.service_id = '$(u 9802)')"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9801)','$A','R98 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9810 + s)::text, 12, '0'))::uuid, '$A', '$(u 9801)', 'R98 stop ' || s, s, 'both' from generate_series(1, 3) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 9802)','$A','$(u 9801)','R98 shuttle','forward', true, true);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9820 + n)::text, 12, '0'))::uuid, '$A', 'R98-' || n, case when n = 7 then 3 else 4 end, 'active' from generate_series(1, 9) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9840 + n)::text, 12, '0'))::uuid, '$A', 'R98 driver ' || n, '+2010098' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 4) n;
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9820 + $1)))','driver_id','$(u $((9840 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
[ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 9802)'::uuid, $TODAY, jsonb_build_array($(veh 1),$(veh 2),$(veh 3),$(veh 4)), 'r98-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 4 buses (spares 5..9 free, bus 7 has 3 seats)" || bad "setup: start day"
clear_rl
for n in 1 2 3 4; do call $MGR "public.shuttle_open_loading('$(sess $((9820 + n)))'::uuid, 'ready', 'r98-ol-$n')" >/dev/null; clear_rl; done

# 1. two swaps, one spare bus (9825)
( call $MGR "public.shuttle_replace_vehicle('$(sess 9821)'::uuid, '$(u 9825)'::uuid, 'race one', 'r98-s1a')" > /tmp/r98.1a ) &
( call $MGR "public.shuttle_replace_vehicle('$(sess 9822)'::uuid, '$(u 9825)'::uuid, 'race two', 'r98-s1b')" > /tmp/r98.1b ) & wait
res=$(cat /tmp/r98.1a /tmp/r98.1b | sort | tr '\n' ' ')
case "$res" in "23505 replaced "|"replaced 23505 ") ok "two swaps, one bus: exactly one replaced ($res)";; *) bad "two swaps, one bus: $res";; esac
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where vehicle_id = '$(u 9825)' and state <> 'completed'")" = 1 ] && ok "exactly one live session on the spare bus" || bad "live sessions on the spare bus"
[ "$(drift)" = 0 ] && ok "no drift after the first race" || bad "drift after the first race"
clear_rl

# 2. two managers, one session (bus 3 -> 9826 or 9828)
R3=$(run_of 9823)
( call $MGR "public.shuttle_replace_vehicle('$(sess 9823)'::uuid, '$(u 9826)'::uuid, 'manager one', 'r98-s2a')" > /tmp/r98.2a ) &
( call $MGR "public.shuttle_replace_vehicle('$(sess 9823)'::uuid, '$(u 9828)'::uuid, 'manager two', 'r98-s2b')" > /tmp/r98.2b ) & wait
res=$(cat /tmp/r98.2a /tmp/r98.2b | sort | tr '\n' ' ')
[ "$res" = "already_replaced replaced " ] && ok "two managers, one session: one replaced, one already_replaced" || bad "two managers, one session: $res"
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where current_run_id = '$R3' and state <> 'completed'")" = 1 ] && ok "the run has exactly one live carrier" || bad "carriers of the run"
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where vehicle_id in ('$(u 9826)','$(u 9828)')")" = 1 ] && ok "only one of the two spare buses was taken" || bad "spare buses taken"
clear_rl

# 3. swap vs walk-ins: bus 4 holds 2 seats, 4 more one-seat walk-ins race a swap to the 3-seat bus 7 (any order must stay consistent)
S4=$(sess 9824); R4=$(run_of 9824)
for k in 1 2; do call $MGR "public.shuttle_add_walk_in('$S4'::uuid, 1, 1, 'r98-pre$k')" >/dev/null; clear_rl; done
( call $MGR "public.shuttle_replace_vehicle('$S4'::uuid, '$(u 9827)'::uuid, 'smaller bus', 'r98-s3')" > /tmp/r98.3s ) &
for k in 1 2 3 4; do ( call $MGR "public.shuttle_add_walk_in('$S4'::uuid, 1, 1, 'r98-wk$k')" > /tmp/r98.3w$k ) & done; wait
sw=$(cat /tmp/r98.3s)
case "$sw" in replaced|no_capacity) ok "swap vs walk-ins: swap answered $sw";; *) bad "swap vs walk-ins: swap answered $sw";; esac
[ "$(drift)" = 0 ] && ok "no drift after swap vs walk-ins" || bad "drift after swap vs walk-ins"
[ "$(sql -c "select count(*) from shuttle_run_segments g where g.run_id = '$R4' and g.confirmed_seats > g.capacity")" = 0 ] && ok "no segment over its capacity" || bad "segment over capacity"
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where current_run_id = '$R4' and state <> 'completed'")" = 1 ] && ok "one live carrier for the run" || bad "carriers for the run"
if [ "$sw" = replaced ]; then
  [ "$(sql -c "select max(confirmed_seats) <= 3 from shuttle_run_segments where run_id = '$R4'")" = t ] && ok "swapped: seats fit the 3-seat bus" || bad "swapped but seats exceed 3"
else
  [ "$(sql -c "select max(confirmed_seats) from shuttle_run_segments where run_id = '$R4'")" = 4 ] && ok "refused: the old bus filled up (4 seats) before the swap" || bad "refused but bus not full"
fi
clear_rl

# 4. swap vs depart on the same session (the session now on bus 9825 is loading)
S1=$(sess 9825)
( call $MGR "public.shuttle_replace_vehicle('$S1'::uuid, '$(u 9829)'::uuid, 'race depart', 'r98-s4')" > /tmp/r98.4s ) &
( call $MGR "public.shuttle_depart('$S1'::uuid, 'loading', 'r98-d4')" > /tmp/r98.4d ) & wait
res="$(cat /tmp/r98.4s)/$(cat /tmp/r98.4d)"
case "$res" in replaced/P0001|23514/in_transit) ok "swap vs depart: exactly one wins ($res)";; *) bad "swap vs depart: $res";; esac
[ "$(sql -c "select count(*) from shuttle_legs l join shuttle_vehicle_sessions s on s.id = l.session_id where s.state = 'completed' and s.id = '$S1'")" = 0 ] && ok "no leg was created on a swapped-out session" || bad "leg on a swapped-out session"
[ "$(drift)" = 0 ] && ok "no drift at the end" || bad "drift at the end"

sql <<SQL >/dev/null
update plan_entitlements set bool_value = $( [ "$F" = null ] && echo null || echo "$F" ) where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = $( [ "$M" = null ] && echo null || echo "$M" ) where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
SQL
exit $fail
