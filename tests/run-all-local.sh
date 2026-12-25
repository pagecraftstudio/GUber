#!/usr/bin/env bash
# Everything provable WITHOUT a live Supabase project: local Postgres 16 + PostgREST 12. NOT live Supabase validation.
# Needs: psql as a Postgres superuser (PSQL=...), a postgrest binary (POSTGREST=/path), Node deps installed.
# Isolation: three throw-away databases, each rebuilt from migrations, so no suite sees another suite's data:
#   bus_sql  SQL assertion suites 02..16 + lock oracle
#   bus_int  PostgREST integration: services + booking (pristine, website unpublished)
#   bus_web  PostgREST integration: customer-web (seeded by tests/integration/seed-customer-web.sql)
#   bus_idem PostgREST integration: customer idempotency + cancellation (seed-customer-web + seed-customer-idempotency)
#   bus_rl   PostgREST integration: rate limiting with real policy values (seed-customer-web + seed-tickets)
set -uo pipefail
cd "$(dirname "$0")/.."
PSQL="${PSQL:-psql}"; POSTGREST="${POSTGREST:-postgrest}"; export PSQL
SECRET="0123456789abcdef0123456789abcdef0123"; PORT=3100; fail=0
step() { echo; echo "== $*"; }

serve() { # $1 = database
  pkill -9 -x postgrest 2>/dev/null; sleep 1
  cat > /tmp/pgrst.conf <<CONF
db-uri = "postgres://authenticator:pw@127.0.0.1:5432/$1"
db-schemas = "public"
db-anon-role = "anon"
jwt-secret = "$SECRET"
server-port = $PORT
CONF
  setsid nohup "$POSTGREST" /tmp/pgrst.conf >/tmp/pgrst.log 2>&1 &
  for _ in $(seq 1 20); do curl -sf -m 2 -X POST "http://127.0.0.1:$PORT/rpc/public_search_trips" -H 'content-type: application/json' -d '{}' >/dev/null && return 0; sleep 0.5; done
  echo "PostgREST did not come up for $1"; tail -3 /tmp/pgrst.log; return 1
}
itest() { PGRST_URL="http://127.0.0.1:$PORT" PGRST_JWT_SECRET="$SECRET" VITE_CONFIG_NATIVE_IGNORE_WARNING=true npx vitest run -c vitest.integration.config.ts "$@"; }

step "unit + typecheck"
npx tsc --noEmit; rc=$?; echo "tsc exit $rc"; [ $rc = 0 ] || fail=1
npx vitest run src; rc=$?; echo "vitest exit $rc"; [ $rc = 0 ] || fail=1

step "SQL suites on bus_sql"
DB=bus_sql bash tests/integration/reset-db.sh >/dev/null || fail=1
for f in 02_tests 03_auth_tests 04_tenant_guard_tests 05_booking_tests 06_trip_machine_tests 07_customer_identity_tests 08_customer_booking_web_tests 09_idempotency_cancel_tests 10_tickets_boarding_tests 11_platform_foundation_tests 12_platform_overview_tests 13_company_management_tests 14_subscription_management_tests 15_audit_logs_tests 16_rate_limit_tests 17_lifecycle_policy_tests 18_offset_cap_tests 19_my_company_readonly_tests 20_route_stops_plan_usage_tests 21_member_management_route_create_tests 22_dashboard_customers_settings_roles_tests 23_driver_team_link_tests 24_regular_trips_tests 25_round_trips_tests 26_round_trip_booking_tests 27_company_timezone_tests 28_booking_amount_list_tests 29_route_return_pairs_tests 30_route_subscriptions_tests 31_route_subscription_dashboard_tests 32_member_subscription_reads_tests 33_subscription_scan_boarding_tests 34_subscription_revoke_expiry_tests 35_subscription_reports_tests 36_subscription_renewal_notices_tests 37_domains_foundation_tests 38_domain_rpcs_tests 39_website_publishing_tests 40_website_preview_tests 41_website_security_matrix_tests 42_media_upload_tests 43_website_starter_tests 44_hero_image_tests 45_website_theme_tests 46_section_style_tests 47_subscriptions_section_tests 48_masar_qr_scan_card_tests 49_notification_core_tests 50_booking_wizard_tests 51_subscriber_free_trips_tests 52_notification_events_tests 53_captcha_passes_tests 54_captcha_round_trip_tests 55_invite_no_oauth_tests 56_driver_dashboard_tests 57_trip_ratings_tests 58_platform_ratings_tests 59_admin_plans_tests 60_acting_as_tests 61_my_context_acting_tests 62_platform_security_review_tests 63_analytics_core_tests 64_analytics_catalog_tests 65_analytics_rollups_tests 66_analytics_ingest_gate_tests 67_analytics_daily_job_tests 68_analytics_site_event_tests 69_shuttle_foundations_tests 70_shuttle_days_sessions_tests 71_shuttle_leg_engine_tests 72_shuttle_capacity_core_tests 73_shuttle_request_intake_tests 74_shuttle_tickets_walkin_tests 75_shuttle_requests_board_tests 76_shuttle_walkin_setting_tests 77_shuttle_boarding_core_tests 78_shuttle_alight_manifest_tests 79_shuttle_void_identity_tests 80_shuttle_my_driver_sessions_tests 81_shuttle_entitlements_tests 82_shuttle_cash_ledger_tests 83_shuttle_replace_driver_move_booking_tests 84_shuttle_replace_vehicle_tests 85_shuttle_emergency_halt_tests 86_shuttle_notices_tests 87_shuttle_close_reconcile_tests 88_shuttle_notice_templates_tests 89_shuttle_late_payment_tests 90_public_fast_trips_tests 91_public_marketplace_coverage_tests 92_public_route_pages_tests 91_shuttle_lock_order_tests 92_staff_google_tests 93_platform_alert_email_tests 94_month_limit_range_tests 95_authenticated_grants_tests 96_places_tests 97_route_places_tests 98_place_search_tests 99_university_places_tests 100_public_trip_card_info_tests 101_coverage_logo_tests 102_my_trip_suggestions_tests 103_bags_tests 104_bags_company_side_tests 105_bags_passenger_side_tests 106_bag_shipment_requests_tests 107_bags_on_lists_tests 108_bag_request_notice_tests 109_staff_booking_bags_tests 110_subscriber_bags_tests 111_staff_trip_bag_room_tests 112_universities_egypt_tests 113_special_places_tests 114_driver_bag_handover_tests 115_free_layout_section_tests 116_header_look_tests 117_agent_foundation_tests 118_agent_team_read_tests 119_agent_agreements_tests 120_agent_booking_requests_tests 121_agent_money_tests 122_agent_settlements_tests 123_agent_refunds_tests 124_agent_sell_tickets_tests 125_agent_approvers_list_tests 126_agent_reports_acceptance_tests 127_payment_ledger_tests 128_finance_access_revenue_tests 129_finance_expenses_tests 130_finance_profit_tests 131_finance_payroll_tests 132_finance_close_export_tests 133_finance_hardening_tests; do
  $PSQL -q -d bus_sql -f "supabase/tests/$f.sql" > "/tmp/$f.log" 2>&1 || true
  p=$($PSQL -tA -d bus_sql -c "select count(*) filter (where ok) from t.results"); n=$($PSQL -tA -d bus_sql -c "select count(*) filter (where not ok) from t.results")
  echo "$f: cumulative passed=$p failed=$n"; [ "$n" = "0" ] || fail=1
done
DB=bus_sql bash supabase/tests/lock-oracle.sh; rc=$?; echo "lock-oracle exit $rc"; [ $rc = 0 ] || fail=1
DB=bus_sql bash supabase/tests/publish-race.sh; rc=$?; echo "publish-race exit $rc"; [ $rc = 0 ] || fail=1
# Each shuttle race gets its own database (migrations + fixtures + suite 70, plan caps lifted): they leave fixtures behind and need real caps headroom.
for r in day leg capacity intake ticket boarding alight entitlement replace swap halt close; do
  DB=bus_sql bash tests/integration/reset-db.sh >/dev/null || fail=1
  $PSQL -q -d bus_sql -f supabase/tests/70_shuttle_days_sessions_tests.sql >/dev/null 2>&1
  $PSQL -q -d bus_sql -c "update plan_entitlements set int_value = 400 where key in ('max_shuttle_vehicles','max_buses','max_drivers','max_routes') and plan_id = (select id from plans where code = 'professional')" -c "update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional')" >/dev/null
  DB=bus_sql bash supabase/tests/shuttle-$r-race.sh; rc=$?; echo "shuttle-$r-race exit $rc"; [ $rc = 0 ] || fail=1
done

step "integration: services + booking on pristine bus_int"
DB=bus_int bash tests/integration/reset-db.sh >/dev/null || fail=1
serve bus_int || fail=1
itest tests/integration/services.int.test.ts tests/integration/booking.int.test.ts; rc=$?; echo "integration(services+booking) exit $rc"; [ $rc = 0 ] || fail=1

step "integration: customer-web on seeded bus_web"
DB=bus_web bash tests/integration/reset-db.sh >/dev/null || fail=1
$PSQL -q -v ON_ERROR_STOP=1 -d bus_web -f tests/integration/seed-customer-web.sql || fail=1
serve bus_web || fail=1
itest tests/integration/customer-web.int.test.ts tests/integration/public-search.int.test.ts; rc=$?; echo "integration(customer-web) exit $rc"; [ $rc = 0 ] || fail=1

step "integration: bookings list (search, filters, sort, paid amount) on pristine bus_list"
DB=bus_list bash tests/integration/reset-db.sh >/dev/null || fail=1
serve bus_list || fail=1
itest tests/integration/bookings-list.int.test.ts; rc=$?; echo "integration(bookings-list) exit $rc"; [ $rc = 0 ] || fail=1

step "integration: customer idempotency + cancellation on seeded bus_idem (real parallel HTTP)"
DB=bus_idem bash tests/integration/reset-db.sh >/dev/null || fail=1
$PSQL -q -v ON_ERROR_STOP=1 -d bus_idem -f tests/integration/seed-customer-web.sql -f tests/integration/seed-customer-idempotency.sql || fail=1
serve bus_idem || fail=1
itest tests/integration/customer-idempotency.int.test.ts; rc=$?; echo "integration(customer-idempotency) exit $rc"; [ $rc = 0 ] || fail=1

step "integration: tickets + driver boarding on seeded bus_tix (real parallel HTTP)"
DB=bus_tix bash tests/integration/reset-db.sh >/dev/null || fail=1
$PSQL -q -v ON_ERROR_STOP=1 -d bus_tix -f tests/integration/seed-customer-web.sql -f tests/integration/seed-tickets.sql || fail=1
serve bus_tix || fail=1
itest tests/integration/tickets.int.test.ts; rc=$?; echo "integration(tickets) exit $rc"; [ $rc = 0 ] || fail=1

step "integration: rate limiting (0020) on seeded bus_rl (real parallel HTTP, real policy values)"
DB=bus_rl bash tests/integration/reset-db.sh >/dev/null || fail=1
$PSQL -q -v ON_ERROR_STOP=1 -d bus_rl -f tests/integration/seed-customer-web.sql -f tests/integration/seed-tickets.sql || fail=1
serve bus_rl || fail=1
itest tests/integration/rate-limit.int.test.ts; rc=$?; echo "integration(rate-limit) exit $rc"; [ $rc = 0 ] || fail=1

step "integration: Super Admin audit log on bus_aud (real HTTP)"
DB=bus_aud bash tests/integration/reset-db.sh >/dev/null || fail=1
serve bus_aud || fail=1
itest tests/integration/audit.int.test.ts; rc=$?; echo "integration(audit) exit $rc"; [ $rc = 0 ] || fail=1

step "staging scripts (applier, seed guard, bootstrap, cleanup gate)"
bash tests/staging/db-scripts.sh | grep -E "^(FAIL|== STAGING)"; [ "${PIPESTATUS[0]}" = 0 ] || fail=1

pkill -9 -x postgrest 2>/dev/null
if [ -n "${E2E_TOOLS:-}" ]; then   # real browser (production build + next start) + local Postgres/PostgREST + GoTrue STUB. Needs puppeteer-core + CHROME_PATH or @sparticuz/chromium.
  step "browser e2e: guest/sign-in/booking flow"
  bash tests/e2e/run-e2e.sh flow.mjs 0; rc=$?; echo "e2e(flow) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: customer QR tickets + driver boarding page"
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh tickets.mjs 1; rc=$?; echo "e2e(tickets) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: customer portal, isolation, cancellation, capacity, history"
  EXTRA_SEED=tests/e2e/seed-portal.sql SKIP_BUILD=1 bash tests/e2e/run-e2e.sh portal.mjs 0; rc=$?; echo "e2e(portal) exit $rc"; [ $rc = 0 ] || fail=1
  EXTRA_SEED=tests/e2e/seed-portal.sql SKIP_BUILD=1 bash tests/e2e/run-e2e.sh booking-payment.mjs 0; rc=$?; echo "e2e(booking-payment) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh staff-google.mjs 0; rc=$?; echo "e2e(staff-google) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: platform audit logs viewer"
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh audit.mjs 1; rc=$?; echo "e2e(audit) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: hosted-smoke script (scripts/smoke/flow-smoke.mjs) against the local stack"
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh flow-smoke-local.mjs 1; rc=$?; echo "e2e(flow-smoke) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: deploy-smoke.sh (incl. /api/public/*) against the local production build"
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh deploy-smoke-local.mjs 1; rc=$?; echo "e2e(deploy-smoke) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: M2 dashboard (route stops, plan-limit messages, permissions, tenant isolation, a11y sweep)"
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-m2.mjs 1; rc=$?; echo "e2e(dashboard-m2) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-users.mjs 1; rc=$?; echo "e2e(dashboard-users) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-drivers-team.mjs 1; rc=$?; echo "e2e(dashboard-drivers-team) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-shuttle.mjs 1; rc=$?; echo "e2e(dashboard-shuttle) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-trips.mjs 1; rc=$?; echo "e2e(dashboard-trips) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-pages.mjs 1; rc=$?; echo "e2e(dashboard-pages) exit $rc"; [ $rc = 0 ] || fail=1
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-rtl.mjs 1; rc=$?; echo "e2e(dashboard-rtl) exit $rc"; [ $rc = 0 ] || fail=1
  step "browser e2e: sign-out + protected routes"
  SKIP_BUILD=1 bash tests/e2e/run-e2e.sh signout.mjs 1; rc=$?; echo "e2e(signout) exit $rc"; [ $rc = 0 ] || fail=1
else echo "(browser e2e skipped: set E2E_TOOLS to run it)"; fi
echo; echo "== OVERALL: $([ $fail = 0 ] && echo PASS || echo FAIL)"; exit $fail
