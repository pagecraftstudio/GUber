import { AppError, type AppErrorCode } from '@/lib/errors';

/** Shape of a PostgREST / supabase-js error. */
export type DbErrorLike = { code?: string; message?: string; details?: string | null; hint?: string | null };

type Rule = { match: RegExp; code: AppErrorCode; detail: string; fields?: Record<string, string> };

// Named constraints and trigger messages from migrations 0002-0007. Matching on the name keeps the mapping
// independent of column order, and anything unknown falls through to a generic class below.
const RULES: Rule[] = [
  // exclusion constraints: the DB is the authority on double-booking (race-free)
  { match: /trips_bus_no_overlap/, code: 'conflict', detail: 'bus_conflict' },
  { match: /trips_driver_no_overlap/, code: 'conflict', detail: 'driver_conflict' },
  // unique constraints / indexes
  { match: /buses_company_id_plate_number_key/, code: 'conflict', detail: 'plate_number_taken', fields: { plateNumber: 'taken' } },
  { match: /routes_code_uq/, code: 'conflict', detail: 'route_code_taken', fields: { code: 'taken' } },
  { match: /customers_phone_uq/, code: 'conflict', detail: 'customer_phone_taken', fields: { phone: 'taken' } },
  { match: /drivers_user_uq/, code: 'conflict', detail: 'driver_user_taken' },
  { match: /route_stops_order_uq/, code: 'conflict', detail: 'stop_order_taken', fields: { stopOrder: 'taken' } },
  { match: /company_invites_one_pending_idx/, code: 'conflict', detail: 'invite_pending', fields: { email: 'pending' } },
  // check constraints
  { match: /trips_seats_valid/, code: 'business_rule', detail: 'seats_exceed_capacity' },
  { match: /trips_assigned_when_live/, code: 'business_rule', detail: 'bus_and_driver_required' },
  { match: /company_settings_locales_valid/, code: 'validation', detail: 'locale_not_supported', fields: { defaultLocale: 'locale_not_supported' } },
  { match: /trips_times_valid/, code: 'validation', detail: 'arrival_before_departure', fields: { arrivalAt: 'must_be_after_departure' } },
  // trigger messages (0004, 0007)
  { match: /bus is not active/, code: 'business_rule', detail: 'bus_inactive', fields: { busId: 'inactive' } },
  { match: /driver is not active/, code: 'business_rule', detail: 'driver_inactive', fields: { driverId: 'inactive' } },
  { match: /exceeds bus capacity/, code: 'business_rule', detail: 'capacity_exceeds_bus', fields: { capacity: 'exceeds_bus_capacity' } },
  { match: /stop does not belong to the trip route/, code: 'business_rule', detail: 'stop_not_on_route' },
  { match: /at least one active owner/, code: 'business_rule', detail: 'last_owner' },
  { match: /user already belongs to a company/, code: 'conflict', detail: 'user_already_member', fields: { email: 'already_member' } },
  { match: /unknown role/, code: 'validation', detail: 'unknown_role', fields: { roleKey: 'unknown' } },
  { match: /invalid email/, code: 'validation', detail: 'invalid_email', fields: { email: 'invalid' } },
  // platform company management RPCs (0017)
  { match: /companies_slug_key/, code: 'conflict', detail: 'slug_taken', fields: { slug: 'taken' } },
  { match: /invalid slug/, code: 'validation', detail: 'invalid_slug', fields: { slug: 'invalid_slug' } },
  { match: /reserved slug/, code: 'validation', detail: 'reserved_slug', fields: { slug: 'reserved_slug' } },
  { match: /invalid company name/, code: 'validation', detail: 'invalid_name', fields: { name: 'invalid' } },
  { match: /unknown plan/, code: 'validation', detail: 'unknown_plan', fields: { planCode: 'unknown_plan' } },
  { match: /invalid trial days/, code: 'validation', detail: 'invalid_trial_days', fields: { trialDays: 'invalid' } },
  { match: /invalid contact email/, code: 'validation', detail: 'invalid_contact_email', fields: { contactEmail: 'invalid' } },
  { match: /invalid country/, code: 'validation', detail: 'invalid_country', fields: { country: 'invalid_country' } },
  { match: /reason required/, code: 'validation', detail: 'reason_required', fields: { reason: 'reason_required' } },
  { match: /invalid note/, code: 'validation', detail: 'invalid_note', fields: { body: 'invalid' } },
  { match: /invalid company status transition/, code: 'business_rule', detail: 'company_transition_invalid' },
  // platform subscription management RPCs (0018)
  { match: /invalid billing interval/, code: 'validation', detail: 'invalid_billing_interval', fields: { billingInterval: 'invalid' } },
  { match: /invalid subscription status transition/, code: 'business_rule', detail: 'subscription_transition_invalid' },
  { match: /invalid subscription status/, code: 'validation', detail: 'invalid_subscription_status', fields: { status: 'invalid' } },
  { match: /invalid period/, code: 'validation', detail: 'invalid_period', fields: { days: 'invalid_period' } },
  { match: /subscription period ended/, code: 'business_rule', detail: 'subscription_period_ended' },
  { match: /subscription not extendable/, code: 'business_rule', detail: 'subscription_not_extendable' },
  { match: /company cancelled/, code: 'business_rule', detail: 'company_cancelled' },
  // audit read RPCs (0019)
  { match: /invalid filter|invalid range|invalid cursor|invalid limit/, code: 'validation', detail: 'invalid_filter' },
  { match: /audit entry not found/, code: 'not_found', detail: 'audit_not_found' },
  // acting as a company (0065)
  { match: /deleting is not allowed while acting/, code: 'business_rule', detail: 'acting_no_delete' },
  { match: /company is not active: it can be read/, code: 'business_rule', detail: 'acting_company_inactive' },
  { match: /no active acting session/, code: 'not_found', detail: 'acting_no_session' },
  // ratings (0061)
  { match: /not boarded/, code: 'business_rule', detail: 'rating_not_boarded' },
  { match: /rating not open yet/, code: 'business_rule', detail: 'rating_not_open' },
  { match: /rating window closed/, code: 'business_rule', detail: 'rating_closed' },
  { match: /trip not rateable/, code: 'business_rule', detail: 'rating_not_rateable' },
  { match: /already rated/, code: 'conflict', detail: 'already_rated' },
  { match: /invalid stars/, code: 'validation', detail: 'invalid_stars' },
  // driver <-> team link (0026)
  { match: /driver already has a login/, code: 'business_rule', detail: 'driver_has_login' },
  { match: /member already linked to a driver/, code: 'business_rule', detail: 'member_has_driver' },
  { match: /owner cannot be a driver login/, code: 'business_rule', detail: 'owner_not_driver' },
  { match: /driver (invite|role) needs a driver record/, code: 'business_rule', detail: 'driver_needs_record' },
  { match: /driver record unavailable/, code: 'conflict', detail: 'driver_unavailable' },
  { match: /driver is inactive/, code: 'business_rule', detail: 'driver_inactive', fields: { driverId: 'inactive' } },
  // member management (0025)
  { match: /cannot change your own (role|status)/, code: 'business_rule', detail: 'cannot_change_self' },
  // route stops (0024)
  { match: /route stop has bookings/, code: 'business_rule', detail: 'stop_has_bookings' },
  // route subscriptions (0034): member side messages
  { match: /already booked for this day/, code: 'conflict', detail: 'already_booked_day' },
  { match: /you already have an open request or active subscription/, code: 'conflict', detail: 'subscription_open' },
  { match: /you already have an active subscription for this plan/, code: 'conflict', detail: 'subscription_active' },
  { match: /renewal opens \d+ days before your subscription ends/, code: 'business_rule', detail: 'renewal_too_early' },
  { match: /subscription is not valid on that date/, code: 'business_rule', detail: 'subscription_not_valid_on_date' },
  { match: /a valid phone number is required on your profile/, code: 'validation', detail: 'profile_phone_required' },
  { match: /payment details required/, code: 'validation', detail: 'payment_details_required' },
  { match: /invalid instapay address/, code: 'validation', detail: 'invalid_instapay_address', fields: { instapayAddress: 'invalid' } },
  { match: /invalid payment deadline/, code: 'validation', detail: 'invalid_payment_deadline', fields: { paymentDeadlineHours: 'invalid' } },
  { match: /phone already registered for this company/, code: 'conflict', detail: 'phone_taken_in_company' },
  { match: /plan period already ended/, code: 'business_rule', detail: 'plan_period_ended' },
  { match: /only a pending request can be decided/, code: 'business_rule', detail: 'request_not_pending' },
  { match: /subscription is not active/, code: 'business_rule', detail: 'subscription_not_active' },
  { match: /booking cannot be cancelled$/, code: 'business_rule', detail: 'revoke_booking_not_cancellable' },
  { match: /subscription is not open/, code: 'business_rule', detail: 'subscription_not_open' },
  // continuous shuttle (0074)
  { match: /the route already has a live shuttle service/, code: 'conflict', detail: 'shuttle_service_exists' },
  { match: /duplicate station pair in fares/, code: 'validation', detail: 'duplicate_fare_pair' },
  { match: /fare stops must belong to the service route|hub stop does not belong to the route/, code: 'business_rule', detail: 'shuttle_stop_not_on_route' },
  // continuous shuttle days (0075)
  { match: /a shuttle day already exists for this date/, code: 'conflict', detail: 'shuttle_day_exists' },
  { match: /bus is already in a live shuttle session/, code: 'conflict', detail: 'shuttle_bus_busy' },
  { match: /driver is already in a live shuttle session/, code: 'conflict', detail: 'shuttle_driver_busy' },
  { match: /bus has a scheduled trip in that window/, code: 'business_rule', detail: 'shuttle_bus_trip_conflict' },
  { match: /driver has a scheduled trip in that window/, code: 'business_rule', detail: 'shuttle_driver_trip_conflict' },
  { match: /route needs at least two active stops/, code: 'business_rule', detail: 'shuttle_route_stops' },
  { match: /shuttle service is not active/, code: 'business_rule', detail: 'shuttle_service_inactive' },
  { match: /day has started and cannot be cancelled/, code: 'business_rule', detail: 'shuttle_day_started' },
  { match: /day is not open/, code: 'business_rule', detail: 'shuttle_day_not_open' },
  { match: /invalid service date/, code: 'validation', detail: 'shuttle_invalid_date' },
  { match: /invalid start station/, code: 'validation', detail: 'shuttle_invalid_start' },
  { match: /invalid vehicle list/, code: 'validation', detail: 'shuttle_invalid_vehicles' },
  // continuous shuttle legs (0076)
  { match: /^stale state: /, code: 'conflict', detail: 'shuttle_stale_state' },
  { match: /action not allowed in state/, code: 'business_rule', detail: 'shuttle_action_not_allowed' },
  { match: /invalid arrival time/, code: 'validation', detail: 'shuttle_invalid_arrival', fields: { occurredAt: 'shuttle_invalid_arrival' } },
  { match: /idempotency key already used by another action/, code: 'validation', detail: 'shuttle_key_reused' },
  { match: /nothing ahead of the last station/, code: 'business_rule', detail: 'shuttle_end_of_run' },
  // continuous shuttle intake (0078) and tickets / walk-ins (0079, 0081): the customer-facing refusals are stable codes at the start of the message
  { match: /^invalid_seats/, code: 'validation', detail: 'shuttle_invalid_seats', fields: { seats: 'shuttle_invalid_seats' } },
  { match: /^invalid_stations/, code: 'validation', detail: 'shuttle_invalid_stations' },
  { match: /^station_passed/, code: 'business_rule', detail: 'shuttle_station_passed' },
  { match: /^too_many_open_requests/, code: 'business_rule', detail: 'shuttle_too_many_open' },
  { match: /^full(\s|$)/, code: 'business_rule', detail: 'shuttle_full' },
  { match: /^invalid phone\s*$/, code: 'validation', detail: 'invalid_phone', fields: { phone: 'invalid_phone' } },
  { match: /tickets are not available for this booking/, code: 'business_rule', detail: 'shuttle_tickets_unavailable' },
  { match: /walk-ins are not allowed for this service/, code: 'business_rule', detail: 'shuttle_walkin_off' },
  // continuous shuttle boarding / alighting / void (0082-0084)
  { match: /^not_arrived/, code: 'business_rule', detail: 'shuttle_not_arrived' },
  { match: /^not_due_here/, code: 'business_rule', detail: 'shuttle_not_due_here' },
  { match: /^invalid_boarding/, code: 'validation', detail: 'shuttle_invalid_boarding' },
  { match: /^passengers_aboard/, code: 'business_rule', detail: 'shuttle_passengers_aboard' },
  { match: /^not_aboard/, code: 'business_rule', detail: 'shuttle_not_aboard' },
  { match: /a shuttle subscription is not valid on scheduled trips/, code: 'business_rule', detail: 'shuttle_plan_not_for_trips' },
  // booking RPCs (0010)
  { match: /invalid phone number/, code: 'validation', detail: 'invalid_phone', fields: { phone: 'invalid_phone' } },
  { match: /idempotency key reused/, code: 'conflict', detail: 'idempotency_conflict' },
  { match: /trip is not open for booking/, code: 'business_rule', detail: 'trip_not_bookable' },
  { match: /trip already departed/, code: 'business_rule', detail: 'trip_departed' },
  { match: /seats per booking exceeded/, code: 'business_rule', detail: 'seats_per_booking_exceeded', fields: { seats: 'too_many' } },
  { match: /not enough seats available/, code: 'business_rule', detail: 'trip_full', fields: { seats: 'not_enough_seats' } },
  { match: /too many bags for this trip|no bag space left on this trip/, code: 'business_rule', detail: 'bags_unavailable', fields: { bags: 'bags_unavailable' } },
  { match: /amount exceeds booking total/, code: 'business_rule', detail: 'amount_exceeds_total', fields: { amount: 'exceeds_total' } },
  { match: /invalid amount/, code: 'validation', detail: 'invalid_amount', fields: { amount: 'invalid' } },
  { match: /booking cannot be cancelled in its current state/, code: 'business_rule', detail: 'booking_not_cancellable' },
  { match: /trip is closed/, code: 'business_rule', detail: 'trip_closed' },
  { match: /trip has not started/, code: 'business_rule', detail: 'trip_not_started' },
  { match: /invalid booking status transition/, code: 'business_rule', detail: 'booking_transition_invalid' },
  // trip state machine (0011)
  { match: /invalid trip status transition/, code: 'business_rule', detail: 'trip_transition_invalid' },
  { match: /trip has bookings|trip has booking history/, code: 'business_rule', detail: 'trip_has_bookings' },
  { match: /trip is not a draft/, code: 'business_rule', detail: 'trip_not_draft' },
  { match: /bookings are never deleted|booking fields are immutable/, code: 'business_rule', detail: 'booking_immutable' },
];

/**
 * Translates a Postgres/PostgREST error into an AppError. The raw error is kept as `cause` for server logs and
 * is never part of the message. Unknown errors become `internal` (fail closed, no information leak).
 */
export function mapDbError(error: DbErrorLike): AppError {
  const text = `${error.message ?? ''} ${error.details ?? ''}`;
  const stopsIssue = /route stops invalid: (\w+)/.exec(text)?.[1]; // save_route_stops (0024): the code after the colon is stable
  if (stopsIssue) return new AppError('validation', { detail: stopsIssue, cause: error });
  const notAccepting = /^not_accepting:(\w+)/.exec(text)?.[1]; // request_booking (0078): why the run does not take requests (day_closed, run_closed, out_of_service, no_stops_ahead)
  if (notAccepting) return new AppError('business_rule', { detail: `shuttle_not_accepting_${notAccepting}`, cause: error });
  const ruled = RULES.find((r) => r.match.test(text));
  const withRule = (r: Rule) =>
    new AppError(r.code, { detail: r.detail, ...(r.fields ? { fields: r.fields } : {}), cause: error });

  switch (error.code) {
    case 'PT429': // 0020 rate limiter (PostgREST answers HTTP 429); `hint` carries the seconds until the window resets
      return new AppError('rate_limited', { ...(/^\d{1,6}$/.test(error.hint ?? '') ? { detail: `retry_after_${error.hint}` } : {}), cause: error });
    case '42501': // RLS violation, missing grant, or trigger-raised
      if (/no active subscription/.test(text)) return new AppError('subscription_required', { cause: error });
      if (/shuttle operations are not included in the plan/.test(text)) return new AppError('forbidden', { detail: 'shuttle_not_in_plan', cause: error });
      // captcha passes (0057): stable details the UI translates; checked before the generic forbidden
      if (/captcha proof invalid/.test(text)) return new AppError('forbidden', { detail: 'captcha_invalid', cause: error });
      if (/captcha required/.test(text)) return new AppError('forbidden', { detail: 'captcha_required', cause: error });
      return new AppError('forbidden', { cause: error });
    case '53400': {
      const limit = /plan limit reached: (\w+)/.exec(text)?.[1];
      return new AppError('plan_limit', { ...(limit ? { detail: limit } : {}), cause: error });
    }
    case '23505': // unique_violation
    case '23P01': // exclusion_violation
      return ruled ? withRule(ruled) : new AppError('conflict', { cause: error });
    case 'P0001': // raise exception without a code: only our own ruled messages are meaningful (stale shuttle state); anything else stays internal
      return ruled ? withRule(ruled) : new AppError('internal', { cause: error });
    case '23503': // foreign_key_violation
      return /update or delete on table/.test(text)
        ? new AppError('conflict', { detail: 'in_use', cause: error })
        : new AppError('validation', { detail: 'invalid_reference', cause: error });
    case '23514': // check_violation (table checks and trigger-raised)
      return ruled ? withRule(ruled) : new AppError('business_rule', { detail: 'check_failed', cause: error });
    case '23502': // not_null_violation
    case '22P02': // invalid_text_representation (for example a malformed uuid)
    case '22007':
    case '22008':
    case '22001': // string_data_right_truncation
    case '22003': // numeric_value_out_of_range
    case '22023': // invalid_parameter_value (raised by our RPCs)
      return ruled ? withRule(ruled) : new AppError('validation', { detail: 'invalid_input', cause: error });
    case 'P0002': // no_data_found: raised by RPCs for "missing OR not yours" (same answer on purpose)
    case 'PGRST116':
      return new AppError('not_found', { cause: error });
    case 'PGRST301': // JWT expired / invalid
    case 'PGRST302':
      return new AppError('unauthenticated', { cause: error });
    default:
      return new AppError('internal', { cause: error });
  }
}
