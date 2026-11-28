#!/usr/bin/env bash
# Shuttle S4c race: tickets + walk-ins. Real concurrent sessions, so it cannot be a SQL suite. DB prepared with migrations + 01 fixtures.
# Usage: DB=bus_sql ./shuttle-ticket-race.sh   (leaves its own fixtures behind; ids 93xx)
#   1. LAST SEAT:        3 of 4 seats confirmed, then a staff CONFIRM and a WALK-IN race for the last seat (6 buses). Exactly one gets it, the other is
#                        no_capacity; tickets = seats; counters = recompute.
#   2. WALK-IN STORM:    8 walk-ins for the single free seat of a bus -> exactly one confirmed, 7 no_capacity.
#   3. SAME-KEY STORM:   8 identical walk-ins (2 seats) -> all answer confirmed, ONE booking, exactly 2 tickets.
#   4. QR ROTATION:      8 concurrent "show my ticket" calls for a 3-seat booking -> no error, afterwards 3 valid tickets, each with its own token hash.
#   5. WALK-IN vs DEPART: a walk-in races the departure (6 rounds on a fresh bus each). Either the walk-in is refused (not loading) or it is confirmed and
#                        then swept to no_show with its ticket void. NEVER a live ticket / confirmed booking behind the bus.
#   6. FORCED LOCK ORDER: walk-in, confirm, request, staff cancel, customer cancel and "show my ticket" started while a transaction holds the day FOR UPDATE and
#                        then touches the runs (what shuttle_cancel_day does) must wait and answer, never deadlock.
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003; OPS=00000000-0000-4000-8000-000000000004; BKG=00000000-0000-4000-8000-000000000005
u() { printf '00000000-0000-4000-8000-%012d' "$1"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
sql() { $PSQL -q -At -d "$DB" "$@"; }
call() { # $1 jwt sub, $2 SQL expression returning jsonb; prints outcome|status|ok, or the sqlstate on error
  $PSQL -q -At -d "$DB" 2>&1 <<SQL | grep -oE 'RESULT [0-9A-Za-z_]+' | head -1 | cut -d' ' -f2
set role authenticated; select set_config('request.jwt.claim.sub','$1',false);
do \$\$ declare r jsonb; begin r := ($2); raise notice 'RESULT %', coalesce(r ->> 'outcome', r ->> 'status', 'ok'); exception when others then raise notice 'RESULT %', sqlstate; end \$\$;
SQL
}
clear_rl() { sql -c "delete from app_private.rate_limit_counters" >/dev/null; }
act() { call $MGR "public.shuttle_$1('$2'::uuid, '$3', '$4')"; }
sess() { sql -c "select id from public.shuttle_vehicle_sessions where vehicle_id = '$(u $((9321 + $1 - 1)))' order by created_at desc limit 1"; }
DAY=""; run() { sql -c "select id from public.shuttle_runs where day_id = '$DAY' and run_no = $1"; }
bk() { sql -c "select id from public.shuttle_bookings where request_key = '$1'"; }
st() { sql -c "select status from public.shuttle_bookings where request_key = '$1'"; }
seg() { sql -c "select string_agg(confirmed_seats::text, ',' order by seg_idx) from public.shuttle_run_segments where run_id = '$(run $1)'"; }
drift() { sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = '$DAY')"; }
tdrift() { sql -c "select count(*) from app_private.shuttle_ticket_drift() d where d.booking_id in (select id from public.shuttle_bookings where day_id = '$DAY')"; }
live() { sql -c "select count(*) from public.shuttle_tickets where status <> 'void' and run_id = '$(run $1)'"; }
addbk() { sql -c "insert into public.shuttle_bookings (company_id, day_id, run_id, customer_id, from_pos, to_pos, seats, request_key) values ('$A','$DAY','$(run $1)','$(u $((9381 + $6)))',$2,$3,$4,'$5')" >/dev/null; }
cust() { u $((9361 + $1)); }
walk() { call $1 "public.shuttle_add_walk_in('$(sess $2)'::uuid, $3, $4, '$5')"; }
decide() { call $1 "public.shuttle_decide_booking('$(bk $2)'::uuid, 'confirm', '$3')"; }

F=$(sql -c "select coalesce(bool_value::text,'null') from plan_entitlements where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')")
M=$(sql -c "select coalesce(int_value::text,'null') from plan_entitlements where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')")
CAP=$(sql -c "select enforced::text from app_private.captcha_config")
sql <<SQL >/dev/null
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 400 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
update app_private.captcha_config set enforced = false;
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9301)','$A','R93 route','a','b');
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type) select ('00000000-0000-4000-8000-' || lpad((9310 + s)::text, 12, '0'))::uuid, '$A', '$(u 9301)', 'R93 stop ' || s, s, 'both' from generate_series(1, 4) s;
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse) values ('$(u 9302)','$A','$(u 9301)','R93 shuttle','forward', true);
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9320 + n)::text, 12, '0'))::uuid, '$A', 'R93-' || n, 4, 'active' from generate_series(1, 16) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9340 + n)::text, 12, '0'))::uuid, '$A', 'R93 driver ' || n, '+2010093' || lpad((4000 + n)::text, 4, '0'), 'active' from generate_series(1, 16) n;
insert into auth.users (id, email) select ('00000000-0000-4000-8000-' || lpad((9361 + n)::text, 12, '0'))::uuid, 'r93-' || n || '@test.dev' from generate_series(1, 16) n;
insert into customers (id, company_id, user_id, full_name, phone) select ('00000000-0000-4000-8000-' || lpad((9381 + n)::text, 12, '0'))::uuid, '$A', ('00000000-0000-4000-8000-' || lpad((9361 + n)::text, 12, '0'))::uuid, 'R93 cust ' || n, '+2010093' || lpad((5000 + n)::text, 4, '0') from generate_series(1, 16) n;
SQL
veh() { echo "jsonb_build_object('bus_id','$(u $((9320 + $1)))','driver_id','$(u $((9340 + $1)))','direction','forward','start_station_idx',0)"; }
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
ARR=""; for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do ARR="$ARR${ARR:+,}$(veh $n)"; done
[ "$(call $MGR "jsonb_build_object('status', public.shuttle_start_day('$(u 9302)'::uuid, $TODAY, jsonb_build_array($ARR), 'r93-day-1') ->> 'replayed')")" = false ] && ok "setup: day started with 16 buses" || { bad "setup: day"; $PSQL -q -At -d "$DB" -c "set role authenticated; select set_config('request.jwt.claim.sub','$MGR',false); select public.shuttle_start_day('$(u 9302)'::uuid, $TODAY, jsonb_build_array($ARR), 'r93-day-dbg')" 2>&1 | tail -3; exit 1; }
DAY=$(sql -c "select id from public.shuttle_operating_days where service_id = '$(u 9302)' and status = 'open'")
OUT=$(mktemp -d); clear_rl
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do [ "$(act open_loading $(sess $i) ready "r93-ol-$i")" = ok ] || bad "setup: open loading $i"; done

# ============================================================ 1. LAST SEAT: confirm vs walk-in
good=0
for i in 1 2 3 4 5 6; do
  addbk $i 0 2 3 "r93-ls-base-$i" $i; addbk $i 0 2 1 "r93-ls-x-$i" $((i + 6)); clear_rl
  [ "$(decide $BKG "r93-ls-base-$i" "r93-ls-b-k-$i")" = confirmed ] || echo "setup: base confirm $i failed"
  ( decide $BKG "r93-ls-x-$i" "r93-ls-x-k-$i" > "$OUT/c$i" ) & ( walk $OPS $i 2 1 "r93-ls-w-$i" > "$OUT/w$i" ) & wait
  c=$(cat "$OUT/c$i"); w=$(cat "$OUT/w$i")
  if { [ "$c" = confirmed ] && [ "$w" = no_capacity ]; } || { [ "$c" = no_capacity ] && [ "$w" = confirmed ]; }; then
    [ "$(seg $i)" = "4,4,0" ] && [ "$(live $i)" = 4 ] && good=$((good + 1)) || echo "odd round $i: seg=$(seg $i) live=$(live $i)"
  else echo "odd round $i: confirm=$c walk-in=$w"; fi
done
[ "$good" = 6 ] && [ "$(drift)" = 0 ] && [ "$(tdrift)" = 0 ] && ok "last seat x6: exactly one of confirm / walk-in wins, tickets = seats (4), counters 4,4,0, drift 0/0" || bad "last seat: $good/6, drift=$(drift)/$(tdrift)"

# ============================================================ 2. WALK-IN STORM on one free seat (bus 7)
addbk 7 0 2 3 "r93-st-base" 7; clear_rl; decide $BKG r93-st-base r93-st-b-k >/dev/null
for n in 1 2 3 4 5 6 7 8; do ( case $((n % 3)) in 0) w=$MGR;; 1) w=$OPS;; 2) w=$MGR;; esac; walk $w 7 2 1 "r93-ws-$n" > "$OUT/s$n" ) & done; wait
c=$(cat "$OUT"/s? | grep -c '^confirmed$'); nc=$(cat "$OUT"/s? | grep -c '^no_capacity$'); o=$(cat "$OUT"/s? | grep -vc -e '^confirmed$' -e '^no_capacity$')
[ "$c" = 1 ] && [ "$nc" = 7 ] && [ "$o" = 0 ] && [ "$(seg 7)" = "4,4,0" ] && [ "$(live 7)" = 4 ] && ok "8 walk-ins for one seat: 1 confirmed, 7 no_capacity, tickets 4, counters 4,4,0" || bad "walk-in storm: $(cat "$OUT"/s? | sort | uniq -c | tr '\n' ' ') seg=$(seg 7) live=$(live 7)"

# ============================================================ 3. SAME-KEY WALK-IN STORM (bus 8, 2 seats)
clear_rl
for n in 1 2 3 4 5 6 7 8; do ( walk $OPS 8 2 2 "r93-wk-same-0001" > "$OUT/k$n" ) & done; wait
[ "$(cat "$OUT"/k? | grep -c '^confirmed$')" = 8 ] && [ "$(sql -c "select count(*) from public.shuttle_bookings where request_key = 'r93-wk-same-0001'")" = 1 ] && [ "$(live 8)" = 2 ] && [ "$(seg 8)" = "2,2,0" ] && ok "same-key walk-in x8: all confirmed, one booking, exactly 2 tickets, counters 2,2,0" || bad "walk-in key storm: $(cat "$OUT"/k? | sort | uniq -c | tr '\n' ' ') live=$(live 8) seg=$(seg 8)"

# ============================================================ 4. QR ROTATION STORM (booking r93-ls-base-1: customer 1, 3 seats)
clear_rl; B=$(bk r93-ls-base-1)
for n in 1 2 3 4 5 6 7 8; do ( call $(cust 1) "jsonb_build_object('outcome', 'ok', 'n', (select count(*) from public.shuttle_my_ticket_qr('$B'::uuid)))" > "$OUT/q$n" ) & done; wait
okq=$(cat "$OUT"/q? | grep -c '^ok$')
valid=$(sql -c "select count(*) from public.shuttle_tickets where booking_id = '$B' and status = 'valid' and token_issued_at is not null")
dist=$(sql -c "select count(distinct token_hash) from public.shuttle_tickets where booking_id = '$B'")
[ "$okq" = 8 ] && [ "$valid" = 3 ] && [ "$dist" = 3 ] && ok "8 concurrent QR calls: no error, 3 valid tickets, 3 distinct hashes" || bad "QR storm: ok=$okq valid=$valid distinct=$dist $(cat "$OUT"/q? | sort | uniq -c | tr '\n' ' ')"

# ============================================================ 5. WALK-IN vs DEPART (buses 9..14, loading at A, empty)
good=0; refused=0; swept=0
for i in 9 10 11 12 13 14; do
  clear_rl
  ( walk $OPS $i 2 1 "r93-wd-$i" > "$OUT/wd$i" ) & ( sleep $(printf '0.%02d' $((RANDOM % 14))); act depart $(sess $i) loading "r93-wd-dep-$i" > "$OUT/dp$i" ) & wait
  w=$(cat "$OUT/wd$i"); s=$(st "r93-wd-$i")
  if [ "$w" = 23514 ] && [ -z "$s" ]; then refused=$((refused + 1)); good=$((good + 1))
  elif [ "$w" = confirmed ] && [ "$s" = no_show ] && [ "$(live $i)" = 0 ] && [ "$(seg $i)" = "0,0,0" ]; then swept=$((swept + 1)); good=$((good + 1))
  else echo "odd round $i: walk-in=$w status=$s live=$(live $i) seg=$(seg $i) depart=$(cat $OUT/dp$i)"; fi
done
printf 'walk-in vs depart: %s refused, %s swept\n' "$refused" "$swept"
behind=$(sql -c "select count(*) from public.shuttle_bookings b where b.day_id = '$DAY' and b.status in ('requested','confirmed') and exists (select 1 from public.shuttle_legs l where l.run_id = b.run_id and l.from_station_idx >= b.from_pos and l.status <> 'interrupted')")
[ "$good" = 6 ] && [ "$behind" = 0 ] && [ "$(drift)" = 0 ] && [ "$(tdrift)" = 0 ] && ok "walk-in vs depart x6: refused or swept to no_show with void ticket, nothing behind the bus, drift 0/0" || bad "walk-in vs depart: $good/6 behind=$behind drift=$(drift)/$(tdrift)"

# ============================================================ 6. FORCED LOCK ORDER (the day is held FOR UPDATE, then the runs are touched)
forced() {
  ( $PSQL -q -At -d "$DB" >"$OUT/f_tx1" 2>&1 <<SQL
begin; select 1 from public.shuttle_operating_days where id = '$DAY' for update; select pg_sleep(2);
update public.shuttle_runs set status = status where day_id = '$DAY'; commit;
SQL
  ) & sleep 0.7; local ans; ans=$(eval "$2"); wait
  if grep -qi 'deadlock' "$OUT/f_tx1"; then bad "forced $1: the day-holding transaction was the deadlock victim"; return; fi
  case "$ans" in 40P01|57014) bad "forced $1: $ans (lock-order bug)";; "") bad "forced $1: no answer";; *) ok "forced $1: waited for the day, answered '$ans', no deadlock";; esac
}
clear_rl; addbk 15 0 1 1 "r93-fc-dec" 2; forced decide 'decide $BKG r93-fc-dec r93-fc-dec-k'
clear_rl; forced walk-in 'walk $OPS 16 2 1 "r93-fc-walk"'
clear_rl; addbk 5 0 1 1 "r93-fc-cs" 3; forced staff-cancel 'call $BKG "public.shuttle_cancel_booking('"'"'$(bk r93-fc-cs)'"'"'::uuid, '"'"'r93-fc-cs-k'"'"', '"'"'forced'"'"')"'
clear_rl; addbk 6 0 1 1 "r93-fc-cc" 4; forced customer-cancel 'call $(cust 4) "public.shuttle_cancel_my_booking('"'"'$(bk r93-fc-cc)'"'"'::uuid, '"'"'r93-fc-cc-k-0001'"'"')"'
clear_rl; forced my-ticket 'call $(cust 2) "jsonb_build_object('"'"'outcome'"'"', '"'"'ok'"'"', '"'"'n'"'"', (select count(*) from public.shuttle_my_ticket_qr('"'"'$(bk r93-ls-base-2)'"'"'::uuid)))"'
clear_rl
forced request 'call $(cust 9) "public.shuttle_request_booking('"'"'$(run 12)'"'"'::uuid, 1, 3, 1, '"'"'R93 Customer 9'"'"', '"'"'+201009350009'"'"', '"'"'r93-fc-req-0001'"'"')"'
clear_rl
[ "$(drift)" = 0 ] && [ "$(tdrift)" = 0 ] && ok "after all scenarios: segment drift 0, ticket drift 0" || bad "drift left behind: $(drift)/$(tdrift)"

sql -c "update plan_entitlements set bool_value = $F where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional')" >/dev/null
sql -c "update plan_entitlements set int_value = $M where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional')" >/dev/null
sql -c "update app_private.captcha_config set enforced = $CAP" >/dev/null
rm -rf "$OUT"; clear_rl
[ $fail = 0 ] && echo "ALL PASS" || echo "FAILURES"; exit $fail
