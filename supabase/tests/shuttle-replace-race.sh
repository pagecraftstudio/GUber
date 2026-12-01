#!/usr/bin/env bash
# Shuttle S7a race: concurrent booking moves and driver swaps. Real concurrent sessions. DB prepared with migrations + 01 fixtures. Leaves its own fixtures behind (ids 97xx).
#   1. FOUR MOVES, ONE SEAT: 4 one-seat bookings on bus A moved at once to bus B that has exactly 1 free seat -> exactly ONE moved, three no_capacity, counters 4 on B, no drift.
#   2. CROSSING MOVES:      booking x A->B and booking y B->A at the same moment (opposite lock directions) -> no deadlock, no drift.
#   3. TWO SWAPS, ONE DRIVER: the same spare driver sent to two sessions at once -> exactly one succeeds, the other is refused by the database (never two live sessions).
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003
u() { printf '00000000-0000-4000-8000-%012d' "$1"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
sql() { $PSQL -q -At -d "$DB" "$@"; }
call() { # $1 jwt sub, $2 SQL expression returning jsonb; prints outcome, or sqlstate on error
  $PSQL -q -At -d "$DB" 2>&1 <<SQL | grep -oE 'RESULT .*' | head -1 | cut -d' ' -f2-
set role authenticated; select set_config('request.jwt.claim.sub','$1',false);
do \$\$ declare r jsonb; begin r := ($2); raise notice 'RESULT %', coalesce(r ->> 'outcome', r ->> 'state', r ->> 'new_driver_id', 'ok'); exception when others then raise notice 'RESULT %', sqlstate; end \$\$;
SQL
}
clear_rl() { sql -c "delete from app_private.rate_limit_counters" >/dev/null; }
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $((9721 + $1 - 1)))' order by created_at desc limit 1"; }
run() { sql -c "select id from public.shuttle_runs where session_id = '$(sess $1)' order by run_no limit 1"; }
bk() { sql -c "select id from public.shuttle_bookings where request_key = '$1'"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9701)','$A','R97 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9710 + s)::text, 12, '0'))::uuid, '$A', '$(u 9701)', 'R97 stop ' || s, s, 'both' from generate_series(1, 3) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 9702)','$A','$(u 9701)','R97 shuttle','forward', true, true);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9720 + n)::text, 12, '0'))::uuid, '$A', 'R97-' || n, 4, 'active' from generate_series(1, 3) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9740 + n)::text, 12, '0'))::uuid, '$A', 'R97 driver ' || n, '+2010097' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 4) n;
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9720 + $1)))','driver_id','$(u $((9740 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
[ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 9702)'::uuid, $TODAY, jsonb_build_array($(veh 1),$(veh 2),$(veh 3)), 'r97-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 3 buses" || bad "setup: start day"
clear_rl
for n in 1 2 3; do call $MGR "public.shuttle_open_loading('$(sess $n)'::uuid, 'ready', 'r97-ol-$n')" >/dev/null; clear_rl; done
for k in 1 2 3 4; do call $MGR "public.shuttle_add_walk_in('$(sess 1)'::uuid, 1, 1, 'r97-a$k')" >/dev/null; clear_rl; done        # bus A: 4 of 4
for k in 1 2 3;   do call $MGR "public.shuttle_add_walk_in('$(sess 2)'::uuid, 1, 1, 'r97-b$k')" >/dev/null; clear_rl; done        # bus B: 3 of 4 (one free seat)

# 1. four moves, one seat
for k in 1 2 3 4; do ( call $MGR "public.shuttle_move_booking('$(bk r97-a$k)'::uuid, '$(run 2)'::uuid, 'balance buses', 'r97-mv-$k')" > /tmp/r97.$k ) & done; wait
res=$(cat /tmp/r97.1 /tmp/r97.2 /tmp/r97.3 /tmp/r97.4 | sort | uniq -c | tr -s ' ' | tr '\n' ';')
[ "$res" = " 1 moved; 3 no_capacity;" ] || [ "$res" = "1 moved; 3 no_capacity;" ] && ok "four moves, one seat: exactly one moved ($res)" || bad "four moves, one seat: $res"
[ "$(sql -c "select string_agg(confirmed_seats::text, ',' order by seg_idx) from shuttle_run_segments where run_id = '$(run 2)'")" = "4,0" ] && ok "target counters 4,0" || bad "target counters"
[ "$(sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select r.id from shuttle_runs r join shuttle_operating_days od on od.id = r.day_id where od.service_id = '$(u 9702)')")" = 0 ] && [ "$(sql -c "select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from shuttle_bookings where request_key like 'r97-%')")" = 0 ] && ok "no drift after storm" || bad "drift after storm"

# 2. crossing moves: one booking each way between bus 2 (full now) and bus 3 (empty): move y (B->C bus) and x (C->B) simultaneously
call $MGR "public.shuttle_add_walk_in('$(sess 3)'::uuid, 1, 1, 'r97-c1')" >/dev/null; clear_rl
Y=$(sql -c "select request_key from shuttle_bookings where request_key like 'r97-b%' limit 1")
( call $MGR "public.shuttle_move_booking('$(bk $Y)'::uuid, '$(run 3)'::uuid, 'cross one', 'r97-x1')" > /tmp/r97.x1 ) &
( call $MGR "public.shuttle_move_booking('$(bk r97-c1)'::uuid, '$(run 2)'::uuid, 'cross two', 'r97-x2')" > /tmp/r97.x2 ) & wait
r1=$(cat /tmp/r97.x1); r2=$(cat /tmp/r97.x2)
case "$r1/$r2" in moved/moved|moved/no_capacity|no_capacity/moved) ok "crossing moves: no deadlock ($r1/$r2)";; *) bad "crossing moves: $r1/$r2";; esac
[ "$(sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select r.id from shuttle_runs r join shuttle_operating_days od on od.id = r.day_id where od.service_id = '$(u 9702)')")" = 0 ] && ok "no drift after crossing moves" || bad "drift after crossing moves"

# 3. two swaps, one driver (driver 4 is free)
( call $MGR "public.shuttle_replace_driver('$(sess 1)'::uuid, '$(u 9744)'::uuid, 'swap one', 'r97-sw-1')" > /tmp/r97.s1 ) &
( call $MGR "public.shuttle_replace_driver('$(sess 3)'::uuid, '$(u 9744)'::uuid, 'swap two', 'r97-sw-3')" > /tmp/r97.s3 ) & wait
good=0; for f in /tmp/r97.s1 /tmp/r97.s3; do [ "$(cat $f)" = "$(u 9744)" ] && good=$((good + 1)); done
[ "$good" = 1 ] && ok "two swaps, one driver: exactly one succeeded ($(cat /tmp/r97.s1) / $(cat /tmp/r97.s3))" || bad "two swaps: $(cat /tmp/r97.s1) / $(cat /tmp/r97.s3)"
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where company_id = '$A' and current_driver_id = '$(u 9744)' and state <> 'completed'")" = 1 ] && ok "the driver is in exactly one live session" || bad "driver in two sessions"

sql -c "update plan_entitlements set bool_value = $([ "$F" = null ] && echo null || echo "$F") where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional'); update plan_entitlements set int_value = $M where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')" >/dev/null
[ $fail = 0 ] && echo "ALL PASS" || echo "SOME FAILED"; exit $fail
