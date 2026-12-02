#!/usr/bin/env bash
# Shuttle S7c race: concurrent halt / resume against each other and against arrive. Real concurrent sessions. DB prepared with migrations + 01 fixtures. Leaves fixtures behind (ids 99xx). NOT RUN yet.
#   1. HALT vs ARRIVE:   same bus in transit -> exactly one wins (halted + arrive P0001, or not_in_transit + arrived). Never both, never a leg arrived AND interrupted.
#   2. TWO HALTS:        same session, two keys -> one halted, one already_halted; exactly one interrupted leg.
#   3. TWO RESUMES:      same halted session, two different spare buses, two keys -> one replaced, one already_replaced; the run has ONE live carrier and ONE continuation leg.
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
drift() { sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select r.id from shuttle_runs r join shuttle_operating_days od on od.id = r.day_id where od.service_id = '$(u 9902)')"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9901)','$A','R99 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9910 + s)::text, 12, '0'))::uuid, '$A', '$(u 9901)', 'R99 stop ' || s, s, 'both' from generate_series(1, 3) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 9902)','$A','$(u 9901)','R99 shuttle','forward', true, true);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9920 + n)::text, 12, '0'))::uuid, '$A', 'R99-' || n, 4, 'active' from generate_series(1, 6) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9940 + n)::text, 12, '0'))::uuid, '$A', 'R99 driver ' || n, '+2010099' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 3) n;
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9920 + $1)))','driver_id','$(u $((9940 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
[ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 9902)'::uuid, $TODAY, jsonb_build_array($(veh 1),$(veh 2)), 'r99-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 2 buses (spares 3..6 free)" || bad "setup: day start"
clear_rl
for n in 1 2; do
  call $MGR "public.shuttle_open_loading('$(sess $((9920 + n)))'::uuid, 'ready', 'r99-ol-$n')" >/dev/null; clear_rl
  call $MGR "public.shuttle_depart('$(sess $((9920 + n)))'::uuid, 'loading', 'r99-dep-$n')" >/dev/null; clear_rl
done

# 1. halt vs arrive on bus 1
S1=$(sess 9921)
( call $MGR "public.shuttle_emergency_halt('$S1'::uuid, 'race halt', 'r99-h1')" > /tmp/r99.1h ) &
( call $MGR "public.shuttle_arrive('$S1'::uuid, 'in_transit', 'r99-a1')" > /tmp/r99.1a ) & wait
res="$(cat /tmp/r99.1h)/$(cat /tmp/r99.1a)"
case "$res" in halted/P0001|not_in_transit/arrived) ok "halt vs arrive: exactly one wins ($res)";; *) bad "halt vs arrive: $res";; esac
[ "$(sql -c "select count(*) from shuttle_legs where session_id = '$S1' and status in ('arrived','interrupted')")" = 1 ] && ok "the leg ended exactly one way" || bad "leg ended twice or not at all"
clear_rl

# 2. two halts on bus 2
S2=$(sess 9922)
( call $MGR "public.shuttle_emergency_halt('$S2'::uuid, 'halt one', 'r99-h2a')" > /tmp/r99.2a ) &
( call $MGR "public.shuttle_emergency_halt('$S2'::uuid, 'halt two', 'r99-h2b')" > /tmp/r99.2b ) & wait
res=$(cat /tmp/r99.2a /tmp/r99.2b | sort | tr '\n' ' ')
[ "$res" = "already_halted halted " ] && ok "two halts: one halted, one already_halted" || bad "two halts: $res"
[ "$(sql -c "select count(*) from shuttle_legs where session_id = '$S2' and status = 'interrupted'")" = 1 ] && ok "exactly one interrupted leg" || bad "interrupted legs"
clear_rl

# 3. two resumes of the halted bus 2 onto two different spare buses
R2=$(run_of 9922)
( call $MGR "public.shuttle_resume_after_halt('$S2'::uuid, '$(u 9923)'::uuid, 'spare one', 'r99-r3a')" > /tmp/r99.3a ) &
( call $MGR "public.shuttle_resume_after_halt('$S2'::uuid, '$(u 9924)'::uuid, 'spare two', 'r99-r3b')" > /tmp/r99.3b ) & wait
res=$(cat /tmp/r99.3a /tmp/r99.3b | sort | tr '\n' ' ')
[ "$res" = "already_replaced replaced " ] && ok "two resumes: one replaced, one already_replaced" || bad "two resumes: $res"
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where current_run_id = '$R2' and state <> 'completed'")" = 1 ] && ok "the run has exactly one live carrier" || bad "carriers of the run"
[ "$(sql -c "select count(*) from shuttle_legs where run_id = '$R2' and continuation_of_leg_id is not null")" = 1 ] && ok "exactly one continuation leg" || bad "continuation legs"
[ "$(sql -c "select count(*) from shuttle_vehicle_sessions where vehicle_id in ('$(u 9923)','$(u 9924)')")" = 1 ] && ok "only one spare bus was taken" || bad "spare buses taken"
[ "$(drift)" = 0 ] && ok "no drift at the end" || bad "drift at the end"

sql <<SQL >/dev/null
update plan_entitlements set bool_value = $( [ "$F" = null ] && echo null || echo "$F" ) where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = $( [ "$M" = null ] && echo null || echo "$M" ) where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
SQL
[ $fail = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit $fail
