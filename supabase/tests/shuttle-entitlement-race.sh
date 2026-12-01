#!/usr/bin/env bash
# Shuttle S6a race: one pass, many buses at once. Real concurrent sessions, so it cannot be a SQL suite. DB prepared with migrations + 01 fixtures.
# Usage: DB=bus_sql ./shuttle-entitlement-race.sh   (leaves its own fixtures behind; ids 96xx)
#   1. SAME KEY STORM:      8 identical board_masar calls on one bus -> all answer boarded (replays), ONE boarding, ONE consumed entitlement.
#   2. ONE PASS, 8 BUSES:   the same student scanned on 8 outbound buses at the same moment, 8 different keys -> exactly ONE boarded, the rest no_entitlement,
#                           ONE consumed outbound entitlement, ONE pass booking, segment counters add up to 1, no drift. (row lock + skip locked)
#   3. STRANGER:            a customer pressing "board by MASAR" on a session another transaction has locked is refused at once (authorize BEFORE locking).
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003; CUST=00000000-0000-4000-8000-000000000008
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
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $((9621 + $1 - 1)))' order by created_at desc limit 1"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
MID=$(sql -c "select masar_id from profiles where id = '$CUST'")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9601)','$A','R96 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9610 + s)::text, 12, '0'))::uuid, '$A', '$(u 9601)', 'R96 stop ' || s, s, 'both' from generate_series(1, 3) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse, allow_walk_in) values ('$(u 9602)','$A','$(u 9601)','R96 shuttle','forward', true, false);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9620 + n)::text, 12, '0'))::uuid, '$A', 'R96-' || n, 6, 'active' from generate_series(1, 8) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9640 + n)::text, 12, '0'))::uuid, '$A', 'R96 driver ' || n, '+2010096' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 8) n;
insert into route_plans (id, company_id, route_id, name, price, validity_type, duration_months, model) values ('$(u 9603)','$A','$(u 9601)','R96 pass',100,'duration',3,'shuttle_pair');
insert into route_subscriptions (id, company_id, plan_id, user_id, masar_id, member_name, member_phone, price, currency) values ('$(u 9604)','$A','$(u 9603)','$CUST','$MID','R96 student','+201000096001',100,'EGP');
update route_subscriptions set status = 'active', valid_from = current_date - 1, valid_to = current_date + 60, paid_at = now() where id = '$(u 9604)';
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9620 + $1)))','driver_id','$(u $((9640 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
ARR=""; for n in 1 2 3 4 5 6 7 8; do ARR="$ARR${ARR:+,}$(veh $n)"; done
[ "$(call $MGR "jsonb_build_object('outcome', public.shuttle_start_day('$(u 9602)'::uuid, $TODAY, jsonb_build_array($ARR), 'r96-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 8 buses" || bad "setup: start day"
DAY=$(sql -c "select id from public.shuttle_operating_days where service_id = '$(u 9602)' and status = 'open'")
[ "$(sql -c "select count(*) from shuttle_entitlements where subscription_id = '$(u 9604)' and status = 'available'")" = 2 ] && ok "setup: approval granted the two entitlements" || bad "setup: entitlements"
clear_rl
for n in 1 2 3 4 5 6 7 8; do call $MGR "public.shuttle_open_loading('$(sess $n)'::uuid, 'ready', 'r96-ol-$n')" >/dev/null; clear_rl; done

consumed() { sql -c "select count(*) from shuttle_entitlements where subscription_id = '$(u 9604)' and direction = 'outbound' and status = 'consumed'"; }
passbk() { sql -c "select count(*) from shuttle_bookings where subscription_id = '$(u 9604)'"; }
OUT=$(mktemp -d)

# 1. same-key storm on bus 1
for i in 1 2 3 4 5 6 7 8; do call $MGR "public.shuttle_board_masar('$(sess 1)'::uuid, '$MID', 1, 'r96-same')" > $OUT/s$i & done; wait
[ "$(cat $OUT/s* | sort | uniq -c | tr -s ' ' | tr '\n' ';')" = " 8 boarded;" ] && ok "1. same key x8: all answer boarded" || bad "1. same key: $(cat $OUT/s* | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
[ "$(sql -c "select count(*) from shuttle_boardings where session_id = '$(sess 1)'")" = 1 ] && [ "$(consumed)" = 1 ] && [ "$(passbk)" = 1 ] && ok "1. one boarding, one consumed outbound entitlement, one pass booking" || bad "1. counts: bd $(sql -c "select count(*) from shuttle_boardings where session_id = '$(sess 1)'") consumed $(consumed) bk $(passbk)"

# manager voids it: the ride is back, and now eight buses fight for it
BD=$(sql -c "select id from shuttle_boardings where session_id = '$(sess 1)'")
clear_rl; [ "$(call $MGR "public.shuttle_void_boarding('$BD'::uuid, 'race reset', 'r96-void')")" = voided ] && ok "void gives the ride back" || bad "void"
[ "$(consumed)" = 0 ] && ok "outbound available again" || bad "restore: consumed $(consumed)"

# 2. one pass, 8 buses, 8 keys
clear_rl
for n in 1 2 3 4 5 6 7 8; do call $MGR "public.shuttle_board_masar('$(sess $n)'::uuid, '$MID', 1, 'r96-p2-$n')" > $OUT/b$n & done; wait
R=$(cat $OUT/b* | sort | uniq -c | tr -s ' ' | tr '\n' ';')
[ "$R" = " 1 boarded; 7 no_entitlement;" ] && ok "2. exactly one bus boarded, seven got no_entitlement" || bad "2. outcomes: $R"
[ "$(consumed)" = 1 ] && ok "2. one consumed outbound entitlement" || bad "2. consumed $(consumed)"
[ "$(sql -c "select count(*) from shuttle_bookings where subscription_id = '$(u 9604)' and status = 'boarded'")" = 1 ] && ok "2. one boarded pass booking (the voided one is history)" || bad "2. boarded bookings"
SEG=$(sql -c "select coalesce(sum(confirmed_seats),0) from shuttle_run_segments where run_id in (select id from shuttle_runs where day_id = '$DAY')")
# the first (voided) booking was released by the void; the winner holds one seat on one segment
[ "$SEG" = 1 ] && ok "2. segment counters add up to one seat" || bad "2. segment sum $SEG"
D=$(sql -c "select (select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = '$DAY')) + (select count(*) from app_private.shuttle_ticket_drift())")
[ "$D" = 0 ] && ok "2. no drift" || bad "2. drift $D"

# 3. stranger pressing board_masar while another transaction holds the session lock
S9=$(sess 8)
( $PSQL -q -At -d "$DB" <<SQL >/dev/null 2>&1 &
begin; select 1 from public.shuttle_vehicle_sessions where id = '$S9' for update; select pg_sleep(4); commit;
SQL
); sleep 1
START=$(date +%s%N); R3=$(call $CUST "public.shuttle_board_masar('$S9'::uuid, '$MID', 1, 'r96-stranger')"); MS=$(( ($(date +%s%N) - START) / 1000000 ))
[ "${R3:0:6}" = "P0002:" ] && [ "$MS" -lt 2500 ] && ok "3. stranger refused at once (${MS} ms)" || bad "3. stranger: $R3 after ${MS} ms"
wait

sql <<SQL >/dev/null
update plan_entitlements set bool_value = $( [ "$F" = null ] && echo null || echo "$F" ) where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = $( [ "$M" = null ] && echo null || echo "$M" ) where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
SQL
[ $fail = 0 ] && echo "ALL PASS" || { echo "SOME FAILED"; exit 1; }
