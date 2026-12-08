#!/usr/bin/env bash
# Volume load test for the main (non-shuttle) hot paths, on a LOCAL Postgres: it shows plan, index and lock problems at data volume, not Supabase capacity.
# Usage: DB=bus_load PSQL=psql SCALE=1 ./tests/load/volume-load.sh [clients=32] [seconds=15]
# Remote (Supabase): SKIP_RESET=1 DB=<pooler 6543 URL for the storms> DB_SEED=<session-mode 5432 URL for seeding>, after migrations + tests/01 fixtures + seed-customer-web are applied.
# Prepares DB from migrations + fixtures (tests/integration/reset-db.sh), seeds company A with 400*SCALE buses and drivers, 40 routes, 150 days of trips (60k*SCALE),
# 50k customers and 300k bookings, then runs three storms with pgbench:
#   1. anonymous public_search_trips   2. staff dashboard reads (bookings + upcoming trips, under RLS)   3. staff create_booking on 8 hot trips (capacity 40 each)
# (The dashboard queries filter by company_id exactly like src/features/*/repository.ts; without it RLS forces a full scan, which the app never issues.)
# Checks: no oversell (seats_booked = confirmed seats = capacity), counters equal real rows, p95 latency under LIMIT_MS (reads) / BOOK_LIMIT_MS (writes).
set -u
DB="${DB:-bus_load}"; PSQL="${PSQL:-psql}"; C="${1:-32}"; T="${2:-15}"; SCALE="${SCALE:-1}"; LIMIT_MS="${LIMIT_MS:-250}"; BOOK_LIMIT_MS="${BOOK_LIMIT_MS:-500}"
A=00000000-0000-4000-8000-000000000101; OWNER=00000000-0000-4000-8000-000000000002
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
sql() { $PSQL -q -At -d "${DB_SEED:-$DB}" "$@"; }
fail=0; ok() { echo "PASS  $1"; }; bad() { echo "FAIL  $1"; fail=1; }
W=$(mktemp -d)

echo "== preparing $DB (SCALE=$SCALE)"
if [ "${SKIP_RESET:-0}" != 1 ]; then
  DB="$DB" PSQL="$PSQL" bash "$ROOT/tests/integration/reset-db.sh" >/dev/null 2>&1 || { echo "reset failed"; exit 1; }
  $PSQL -q -d "$DB" -f "$ROOT/tests/integration/seed-customer-web.sql" >/dev/null
fi
NB=$((400 * SCALE))
t0=$(date +%s)
sql <<SQL >/dev/null
update plan_entitlements set int_value = 100000000 where key like 'max_%' and key not in ('max_shuttle_vehicles','max_custom_domains')
  and plan_id = (select id from plans where code = 'professional');
set session_replication_role = replica;      -- seeding only: skip counters/limits/tickets, the numbers are set below
insert into buses (id, company_id, plate_number, capacity, status) select gen_random_uuid(), '$A', 'V-' || n, 40, 'active' from generate_series(1, $NB) n;
insert into drivers (id, company_id, full_name, phone, status) select gen_random_uuid(), '$A', 'V driver ' || n, '+2010' || lpad(n::text, 8, '0'), 'active' from generate_series(1, $NB) n;
insert into routes (id, company_id, name, origin_name, destination_name) select gen_random_uuid(), '$A', 'V route ' || n, 'V-O-' || n, 'V-D-' || n from generate_series(1, 40) n;
create temp table rr as select id, row_number() over (order by name) rn from routes where company_id = '$A' and name like 'V route %';
create temp table bb as select id, row_number() over (order by plate_number) rn from buses where company_id = '$A' and plate_number like 'V-%';
create temp table dd as select id, row_number() over (order by full_name) rn from drivers where company_id = '$A' and full_name like 'V driver %';
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, buffer_minutes, blocked_until, price, capacity, seats_booked, status)
  select gen_random_uuid(), '$A', (select id from rr where rn = 1 + b.rn % 40), b.id, d.id,
         date_trunc('day', now()) + make_interval(days => g) + interval '6 hours', date_trunc('day', now()) + make_interval(days => g) + interval '8 hours', 15,
         date_trunc('day', now()) + make_interval(days => g) + interval '8 hours 15 minutes', 40, 40, 0, 'scheduled'
    from bb b join dd d on d.rn = b.rn cross join generate_series(1, 150) g;
insert into customers (id, company_id, full_name, phone) select gen_random_uuid(), '$A', 'V cust ' || n, '+2011' || lpad(n::text, 8, '0') from generate_series(1, 50000) n;
create temp table tt as select id, row_number() over () rn from trips where company_id = '$A' and route_id in (select id from rr);
create temp table cc as select id, row_number() over () rn from customers where company_id = '$A' and full_name like 'V cust %';
create index on tt (rn); create index on cc (rn);
insert into bookings (company_id, reference, trip_id, customer_id, seats_count, unit_price, total_amount, currency, status, source, created_at)
  select '$A', 'VB' || n, tt.id, cc.id, 1, 40, 40, 'EGP', 'confirmed', 'staff', now() - make_interval(secs => n * 105)   -- spread over ~12 months, like real history
    from generate_series(1, 300000 * $SCALE) n
    join tt on tt.rn = 1 + n % (select count(*) from tt) join cc on cc.rn = 1 + n % 50000;
update trips t set seats_booked = least(40, x.s) from (select trip_id, count(*) s from bookings where company_id = '$A' group by 1) x where x.trip_id = t.id;
-- 8 hot trips for the write storm: fresh buses and drivers, empty, capacity 40
insert into buses (id, company_id, plate_number, capacity, status) select ('00000000-0000-4000-8000-' || lpad((9400 + n)::text, 12, '0'))::uuid, '$A', 'HOT-' || n, 40, 'active' from generate_series(1, 8) n;
insert into drivers (id, company_id, full_name, phone, status) select ('00000000-0000-4000-8000-' || lpad((9500 + n)::text, 12, '0'))::uuid, '$A', 'HOT driver ' || n, '+2012' || lpad(n::text, 8, '0'), 'active' from generate_series(1, 8) n;
insert into trips (id, company_id, route_id, bus_id, driver_id, departure_at, arrival_at, buffer_minutes, blocked_until, price, capacity, seats_booked, status)
  select ('00000000-0000-4000-8000-' || lpad((9600 + n)::text, 12, '0'))::uuid, '$A', (select id from rr where rn = 1), ('00000000-0000-4000-8000-' || lpad((9400 + n)::text, 12, '0'))::uuid,
         ('00000000-0000-4000-8000-' || lpad((9500 + n)::text, 12, '0'))::uuid, now() + interval '200 days', now() + interval '200 days 2 hours', 15, now() + interval '200 days 2 hours 15 minutes', 40, 40, 0, 'scheduled'
    from generate_series(1, 8) n;
create or replace function public.load_try_book(p_trip uuid, p_phone text) returns text language plpgsql as \$f\$
begin perform public.create_booking(p_trip, 'Load', p_phone, 1); return 'ok'; exception when others then return sqlstate; end \$f\$;
grant execute on function public.load_try_book(uuid, text) to authenticated;
analyze;
SQL
echo "      seeded in $(( $(date +%s) - t0 ))s: $(sql -c "select (select count(*) from trips where company_id='$A') || ' trips, ' || (select count(*) from bookings where company_id='$A') || ' bookings, ' || (select count(*) from customers where company_id='$A') || ' customers'")"

p95() { sort -n | awk '{a[NR]=$1} END{ i=int(NR*0.95); if (i<1) i=1; if (NR) print a[i]; else print "n/a" }'; }
storm() { # name script limit
  ( cd "$W" && rm -f pgbench_log.* ) ; pgbench -n -c "$C" -j 4 -T "$T" -l --log-prefix="$W/pgbench_log" -f "$2" "$DB" > "$W/$1.out" 2>&1
  local tps fails n ms
  tps=$(grep -E "^tps" "$W/$1.out" | awk '{print $3}'); n=$(grep -E "number of transactions actually processed" "$W/$1.out" | awk '{print $NF}')
  ms=$(cat "$W"/pgbench_log.* 2>/dev/null | awk '{print $3/1000}' | p95)
  echo "      $1: ${n:-?} transactions, ${tps:-?} tps, p95 ${ms} ms"
  grep -qiE "aborted|ERROR" "$W/$1.out" && { grep -iE "aborted|ERROR" "$W/$1.out" | head -2; bad "$1: client errors"; }
  awk -v m="$ms" -v l="$3" 'BEGIN{exit !(m ~ /^[0-9.]+$/ && m+0 <= l+0)}' && ok "$1: p95 ${ms} ms <= $3 ms" || bad "$1: p95 ${ms} ms over $3 ms"
}

cat > "$W/search.sql" <<'PG'
\set d random(1, 150)
\set r random(1, 40)
BEGIN;
set local role anon;
select count(*) from public.public_search_trips('V-O-' || :r, null, (current_date + :d), null, 50, 0);
COMMIT;
PG
cat > "$W/dash.sql" <<PG
BEGIN;
set local role authenticated;
select set_config('request.jwt.claim.sub', '$OWNER', true);
select id, reference, status from public.bookings where company_id = '$A' order by created_at desc limit 50;
select id, departure_at, seats_booked from public.trips where company_id = '$A' and departure_at >= now() order by departure_at limit 50;
COMMIT;
PG
cat > "$W/book.sql" <<PG
\set hot random(1, 8)
\set n random(1, 100000000)
BEGIN;
set local role authenticated;
select set_config('request.jwt.claim.sub', '$OWNER', true);
select public.load_try_book(('00000000-0000-4000-8000-' || lpad((9600 + :hot)::text, 12, '0'))::uuid, '+2013' || lpad(:n::text, 8, '0'));
COMMIT;
PG

echo "== storms: $C clients, ${T}s each"
sql -c "delete from app_private.rate_limit_counters" >/dev/null 2>&1
storm search "$W/search.sql" "$LIMIT_MS"
storm dashboard "$W/dash.sql" "$LIMIT_MS"
storm booking "$W/book.sql" "$BOOK_LIMIT_MS"

echo "== invariants after the booking storm"
over=$(sql -c "select count(*) from trips where id::text like '00000000-0000-4000-8000-00000000%' and company_id='$A' and (seats_booked > capacity)")
[ "$over" = 0 ] && ok "no hot trip oversold" || bad "oversold trips: $over"
full=$(sql -c "select count(*) from trips t where t.id in (select ('00000000-0000-4000-8000-' || lpad((9600 + n)::text, 12, '0'))::uuid from generate_series(1,8) n) and t.seats_booked = 40")
[ "$full" = 8 ] && ok "all 8 hot trips filled to exactly 40" || bad "hot trips full: $full of 8"
drift=$(sql -c "select count(*) from trips t where t.id in (select ('00000000-0000-4000-8000-' || lpad((9600 + n)::text, 12, '0'))::uuid from generate_series(1,8) n) and t.seats_booked <> (select coalesce(sum(seats_count),0) from bookings b where b.trip_id = t.id and b.status in ('pending','confirmed'))")
[ "$drift" = 0 ] && ok "seat counters equal real bookings" || bad "counter drift on $drift trips"
rm -rf "$W"
[ "$fail" = 0 ] && echo "LOAD TEST PASSED" || { echo "LOAD TEST FAILED"; exit 1; }
