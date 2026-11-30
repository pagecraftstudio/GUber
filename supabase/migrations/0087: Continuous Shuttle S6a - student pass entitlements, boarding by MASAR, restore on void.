-- 0087: Continuous Shuttle S6a - student pass entitlements, boarding by MASAR, restore on void. Builds on 0074-0086.
--
-- DECISIONS (owner, 2026-11-30)
--   S-D1  A shuttle pass IS a route_subscriptions row whose plan has model = 'shuttle_pair'. Purchase and approval reuse request_route_subscription / decide_route_subscription unchanged.
--   S-D2  A pass holds exactly two entitlements: outbound and return. The one a ride consumes is decided ONLY by the run's direction against shuttle_services.outbound_direction
--         (never by station names, station count, boarding or alighting station). It is consumed once, when the passenger successfully boards - not at request or confirm.
--   S-D5  No entitlement at boarding = refused (outcome no_entitlement). The cash-fare fallback (driver or manager authorises, with a payment method from settings) is S6b.
--
-- WHAT
--   shuttle_bookings        + subscription_id, payment_mode ('cash' default | 'subscription'); a subscription booking is one seat.
--   shuttle_entitlements    one row per (subscription, direction): available | consumed | void. consumed_by_boarding_id UNIQUE = never consumed twice.
--   shuttle_entitlement_events  append-only balance history: granted | consumed | void | restored.
--   trigger on route_subscriptions.status: active -> grant 2 rows (shuttle plans only); expired | cancelled -> void the unused ones (covers the expiry job and revoke).
--   trigger on shuttle_alightings kind 'void' (a manager voided a boarding, 0084): the entitlement that boarding consumed becomes available again.
--   shuttle_create_plan     the first RPC that can create a shuttle_pair plan (shuttle.config; the route must have a live shuttle service).
--   shuttle_board_masar     driver or staff boards a pass holder by MASAR QR / typed MASAR id: finds the live pass, checks capacity like a walk-in, creates the 1-seat booking,
--                           boards it and consumes the entitlement in ONE transaction. Business answers are outcomes: boarded, unknown_id, qr_expired, no_subscription, no_entitlement,
--                           already_boarded, no_capacity, not_loading, loading_closed, day_closed. Lock order: day -> session -> run -> entitlement (skip locked).
--   shuttle_boardings.via   + 'masar'.
-- NOT HERE: cash fare / payment ledger (S6b), request-with-pass by the customer, screens and the student balance (S6c).
-- SHORTCUT: a pass holder whose phone already belongs to another customer row of the company gets a booking without a customer link (shown as Walk-in).
-- ROLLBACK: drop triggers shuttle_entitlements_sync (route_subscriptions) and shuttle_entitlement_restore (shuttle_alightings); drop functions public.shuttle_board_masar(uuid,text,integer,text),
--   public.shuttle_create_plan(uuid,text,numeric,text,integer,date,date), app_private.shuttle_entitlements_sync(), app_private.shuttle_entitlement_restore(); drop tables
--   shuttle_entitlement_events, shuttle_entitlements (only while empty); alter shuttle_bookings drop columns payment_mode, subscription_id; restore the via check of 0082.
set search_path = public, extensions;

-- ======================= EXISTING TABLES, ADDITIVE =======================
alter table public.shuttle_boardings drop constraint shuttle_boardings_via_check;
alter table public.shuttle_boardings add constraint shuttle_boardings_via_check check (via in ('ticket', 'walk_in', 'masar'));

alter table public.shuttle_bookings add column subscription_id uuid, add column payment_mode text not null default 'cash' check (payment_mode in ('cash', 'subscription'));
