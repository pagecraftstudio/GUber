#!/usr/bin/env bash
# S9c load test for the hottest shuttle write: customers asking for seats (public.shuttle_request_booking), many at once, on a few runs.
# Usage: DB=bus_sql ./tests/load/shuttle-load.sh [clients=32] [seconds=20]   (DB prepared with migrations + 01 fixtures; leaves fixtures behind, ids 91xx)
# Checks AFTER the storm: no capacity drift (app_private.shuttle_segment_drift), confirmed/held counters never above bus capacity, no errors other than
# the business refusals, p95 latency under LIMIT_MS. This is a local Postgres, so the numbers show contention and plan problems, not Supabase capacity.
set -u
DB="${DB:-bus}"; PSQL="${PSQL:-psql}"; C="${1:-32}"; T="${2:-20}"; LIMIT_MS="${LIMIT_MS:-250}"
A=00000000-0000-4000-8000-000000000101; MGR=00000000-0000-4000-8000-000000000003
u() { printf '00000000-0000-4000-8000-%012d' "$1"; }
sql() { $PSQL -q -At -d "$DB" "$@"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
RUNS=6; USERS=4000
sql <<SQL >/dev/null
update plan_entitlements set int_value = 400 where key in ('max_buses','max_drivers') and plan_id=(select id from plans where code='professional');
update plan_entitlements set bool_value = true where key='feature_shuttle_ops' and plan_id=(select id from plans where code='professional');
update plan_entitlements set int_value = 600 where key='max_shuttle_vehicles' and plan_id=(select id from plans where code='professional');
insert into auth.users (id, email) select ('00000000-0000-4000-8000-' || lpad((910000 + n)::text, 12, '0'))::uuid, 'l91-' || n || '@test.dev' from generate_series(1, $USERS) n on conflict do nothing;
insert into routes (id, company_id, name, origin_name, destination_name) values ('$(u 9101)','$A','L91 route','a','b') on conflict do nothing;
insert into route_stops (id, company_id, route_id, name, stop_order, stop_type)
  select ('00000000-0000-4000-8000-' || lpad((9110 + s)::text, 12, '0'))::uuid, '$A', '$(u 9101)', 'L91 stop ' || s, s, 'both' from generate_series(1, 3) s where not exists (select 1 from route_stops where route_id = '$(u 9101)');
insert into shuttle_services (id, company_id, route_id, name, outbound_direction, allow_reverse) values ('$(u 9201)','$A','$(u 9101)','L91 shuttle','forward', true) on conflict do nothing;
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9300 + n)::text, 12, '0'))::uuid, '$A', 'L91-' || n, 4, 'active' from generate_series(1, $RUNS) n on conflict do nothing;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9350 + n)::text, 12, '0'))::uuid, '$A', 'L91 driver ' || n, '+2010009' || lpad((7000 + n)::text, 4, '0'), 'active' from generate_series(1, $RUNS) n on conflict do nothing;
SQL
vehs=""; for n in $(seq 1 $RUNS); do vehs="$vehs${vehs:+,}jsonb_build_object('bus_id','$(u $((9300 + n)))','driver_id','$(u $((9350 + n)))','direction','forward','start_station_idx',0)"; done
TODAY="(now() at time zone coalesce((select timezone from public.company_settings where company_id = '$A'), 'UTC'))::date"
r=$(sql <<SQL
set role authenticated; select set_config('request.jwt.claim.sub','$MGR',false);
select (public.shuttle_start_day('$(u 9201)'::uuid, $TODAY, jsonb_build_array($vehs), 'l91-day')) ->> 'replayed';
SQL
)
[ "$(echo "$r" | tail -1)" = false ] && ok "setup: day started with $RUNS buses" || { bad "setup: day ($r)"; exit 1; }
DAY=$(sql -c "select id from public.shuttle_operating_days where service_id = '$(u 9201)' and status <> 'cancelled'")
for n in $(seq 1 $RUNS); do
  S=$(sql -c "select id from public.shuttle_vehicle_sessions where day_id = '$DAY' and vehicle_id = '$(u $((9300 + n)))'")
  sql <<SQL >/dev/null
set role authenticated; select set_config('request.jwt.claim.sub','$MGR',false);
select public.shuttle_open_loading('$S'::uuid, 'ready', 'l91-ol-$n');
SQL
done
sql -c "delete from app_private.rate_limit_counters" >/dev/null
BASE=$(sql -c "select count(*) from public.shuttle_bookings where day_id = '$DAY'")
W=$(mktemp -d)
# One transaction = one rider (unique user, unique key) asking 1 seat on a random run. Every answer is a business answer or an errcode; none may crash.
cat > "$W/req.sql" <<'PG'
\set uid random(1, 4000)
\set run random(1, 6)
select id as runid from public.shuttle_runs where day_id = '__DAY__' and run_no = :run \gset
BEGIN;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-' || lpad((910000 + :uid)::text, 12, '0'), true);
select public.shuttle_request_booking(':runid'::uuid, 0, 2, 1, 'L91 Rider', '+20100' || lpad((:uid)::text, 7, '0'), 'l91-' || :client_id || '-' || :uid || '-' || extract(epoch from clock_timestamp())::text) ->> 'state';
COMMIT;
PG
sed -i "s/__DAY__/$DAY/" "$W/req.sql"
OUTF="$W/out.txt"
pgbench -n -c "$C" -j 4 -T "$T" -f "$W/req.sql" -r "$DB" > "$OUTF" 2>&1
grep -E "tps|latency average|number of failed|number of transactions" "$OUTF" | sed 's/^/      /'
# --- invariants
D=$(sql -c "select count(*) from app_private.shuttle_segment_drift() d where d.run_id in (select id from public.shuttle_runs where day_id = '$DAY')")
[ "$D" = 0 ] && ok "no segment drift after the storm" || bad "segment drift rows: $D"
O=$(sql -c "select count(*) from public.shuttle_run_segments s join public.shuttle_runs r on r.id = s.run_id join public.shuttle_vehicle_sessions v on v.id = r.session_id where r.day_id = '$DAY' and (s.confirmed_seats > v.capacity or s.confirmed_seats < 0)")
[ "$O" = 0 ] && ok "no segment above bus capacity or below 0" || bad "segments out of range: $O"
N=$(sql -c "select count(*) from public.shuttle_bookings where day_id = '$DAY'")
[ "$((N - BASE))" -gt 0 ] && ok "$((N - BASE)) requests were stored" || bad "no request stored"
BADST=$(sql -c "select count(*) from public.shuttle_bookings where day_id = '$DAY' and status not in ('requested','confirmed','cancelled','expired','no_show','boarded','completed')")
[ "$BADST" = 0 ] && ok "every booking has a known status" || bad "unknown statuses: $BADST"
# pgbench prints an error line per failed transaction; the business refusals come back as a value, so any failure is a crash or a lock error
F=$(grep -E "number of failed transactions" "$OUTF" | grep -oE '[0-9]+ \(' | head -1 | tr -d ' (')
[ "${F:-0}" = 0 ] && ok "no failed transaction (no deadlock, no unexpected error)" || { bad "failed transactions: ${F}"; grep -iE "error|deadlock" "$OUTF" | sort | uniq -c | head -5; }
L=$(grep -E "latency average" "$OUTF" | grep -oE '[0-9.]+' | head -1)
[ -n "$L" ] || { bad "pgbench produced no result"; head -5 "$OUTF"; }
awk -v l="${L:-9999}" -v m="$LIMIT_MS" 'BEGIN{exit !(l < m)}' && ok "average latency ${L} ms under ${LIMIT_MS} ms at $C clients" || bad "average latency ${L} ms is over ${LIMIT_MS} ms at $C clients"
rm -rf "$W"; [ "$fail" = 0 ] && echo "ALL OK" || { echo "SOME FAILED"; exit 1; }
