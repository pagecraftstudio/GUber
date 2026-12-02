export type ShuttleDirection = 'forward' | 'backward';

export type ShuttleServiceRow = {
  id: string; route_id: string; name: string; outbound_direction: ShuttleDirection; allow_reverse: boolean;
  request_ttl_minutes: number; allow_walk_in: boolean; max_seats_per_request: number; hub_stop_id: string | null;
  is_active: boolean; created_at: string; updated_at: string;
};
export type ShuttleService = {
  id: string; routeId: string; name: string; outboundDirection: ShuttleDirection; allowReverse: boolean;
  requestTtlMinutes: number; allowWalkIn: boolean; maxSeatsPerRequest: number; hubStopId: string | null;
  isActive: boolean; updatedAt: string;
};
export const SERVICE_SELECT =
  'id, route_id, name, outbound_direction, allow_reverse, request_ttl_minutes, allow_walk_in, max_seats_per_request, hub_stop_id, is_active, created_at, updated_at';
export const toService = (r: ShuttleServiceRow): ShuttleService => ({
  id: r.id, routeId: r.route_id, name: r.name, outboundDirection: r.outbound_direction, allowReverse: r.allow_reverse,
  requestTtlMinutes: r.request_ttl_minutes, allowWalkIn: r.allow_walk_in, maxSeatsPerRequest: r.max_seats_per_request,
  hubStopId: r.hub_stop_id, isActive: r.is_active, updatedAt: r.updated_at,
});

export type ShuttleFareRow = { id: string; service_id: string; from_stop_id: string; to_stop_id: string; price: number | string };
export type ShuttleFare = { id: string; serviceId: string; fromStopId: string; toStopId: string; price: number };
export const FARE_SELECT = 'id, service_id, from_stop_id, to_stop_id, price';
export const toFare = (r: ShuttleFareRow): ShuttleFare => ({ id: r.id, serviceId: r.service_id, fromStopId: r.from_stop_id, toStopId: r.to_stop_id, price: Number(r.price) });

// ---- S2: what shuttle_overview / shuttle_start_day return (jsonb, snake_case)
export type SessionState = 'ready' | 'loading' | 'in_transit' | 'arrived' | 'completed' | 'out_of_service';
export type OverviewSession = {
  id: string; state: SessionState; runId: string; runNo: number; direction: ShuttleDirection; capacity: number;
  busId: string; plate: string; driverId: string; driverName: string; stationPos: number; stationName: string;
};
export type DayStatus = 'open' | 'closed' | 'reconciled' | 'cancelled';
export type ShuttleOverview = {
  serviceDate: string;
  day: { id: string; status: DayStatus; openedAt: string; stations: { idx: number; stopId: string; name: string }[] } | null;
  sessions: OverviewSession[];
};
type Json = Record<string, unknown>;
export const toOverview = (raw: unknown): ShuttleOverview => {
  const r = (raw ?? {}) as Json;
  const d = r.day as Json | null;
  return {
    serviceDate: String(r.service_date ?? ''),
    day: d ? {
      id: String(d.id), status: d.status as DayStatus, openedAt: String(d.opened_at),
      stations: ((d.stations as Json[]) ?? []).map((s) => ({ idx: Number(s.idx), stopId: String(s.stop_id), name: String(s.name) })),
    } : null,
    sessions: ((r.sessions as Json[]) ?? []).map((s) => ({
      id: String(s.id), state: s.state as SessionState, runId: String(s.run_id), runNo: Number(s.run_no), direction: s.direction as ShuttleDirection,
      capacity: Number(s.capacity), busId: String(s.bus_id), plate: String(s.plate), driverId: String(s.driver_id), driverName: String(s.driver_name),
      stationPos: Number(s.station_pos), stationName: String(s.station_name ?? ''),
    })),
  };
};
export type StartDayResult = { dayId: string; replayed: boolean; sessionCount: number };
export const toStartResult = (raw: unknown): StartDayResult => {
  const r = (raw ?? {}) as Json;
  return { dayId: String(r.day_id), replayed: r.replayed === true, sessionCount: Array.isArray(r.sessions) ? r.sessions.length : 0 };
};

// ---- S3: shuttle_vehicle_detail and the action results
export type VehicleLeg = { seq: number; status: 'in_transit' | 'arrived' | 'interrupted'; departedAt: string; arrivedAt: string | null; runNo: number; direction: ShuttleDirection; fromName: string; toName: string };
export type VehicleEvent = { kind: string; at: string; actorRole: string; reason: string | null };
export type VehicleDetail = {
  session: { id: string; state: SessionState; stationPos: number; stationName: string; capacity: number; outOfServiceFrom: 'ready' | 'arrived' | 'halted' | null; dayId: string; dayStatus: DayStatus; serviceDate: string; busId: string; plate: string; driverId: string; driverName: string; walkInAllowed: boolean };
  run: { id: string; runNo: number; direction: ShuttleDirection; status: 'planned' | 'active' | 'finished' | 'aborted' };
  stations: string[];
  visit: { id: string; stationPos: number; arrivedAt: string; loadingStartedAt: string | null; loadingClosedAt: string | null; lateRecorded: boolean } | null;
  leg: { id: string; seq: number; fromPos: number; toPos: number; departedAt: string; overdue: boolean } | null;
  legs: VehicleLeg[];
  events: VehicleEvent[];
};
export const toVehicleDetail = (raw: unknown): VehicleDetail => {
  const r = (raw ?? {}) as Json;
  const s = (r.session ?? {}) as Json;
  const run = (r.run ?? {}) as Json;
  const v = r.visit as Json | null;
  const l = r.leg as Json | null;
  return {
    session: {
      id: String(s.id), state: s.state as SessionState, stationPos: Number(s.station_pos), stationName: String(s.station_name ?? ''), capacity: Number(s.capacity),
      outOfServiceFrom: (s.out_of_service_from as 'ready' | 'arrived' | 'halted' | null) ?? null, dayId: String(s.day_id), dayStatus: s.day_status as DayStatus, serviceDate: String(s.service_date),
      busId: String(s.bus_id), plate: String(s.plate), driverId: String(s.driver_id), driverName: String(s.driver_name), walkInAllowed: s.walk_in_allowed === true,
    },
    run: { id: String(run.id), runNo: Number(run.run_no), direction: run.direction as ShuttleDirection, status: run.status as VehicleDetail['run']['status'] },
    stations: ((r.stations as unknown[]) ?? []).map(String),
    visit: v ? { id: String(v.id), stationPos: Number(v.station_pos), arrivedAt: String(v.arrived_at), loadingStartedAt: (v.loading_started_at as string | null) ?? null, loadingClosedAt: (v.loading_closed_at as string | null) ?? null, lateRecorded: v.late_recorded === true } : null,
    leg: l ? { id: String(l.id), seq: Number(l.seq), fromPos: Number(l.from_pos), toPos: Number(l.to_pos), departedAt: String(l.departed_at), overdue: l.overdue === true } : null,
    legs: ((r.legs as Json[]) ?? []).map((x) => ({ seq: Number(x.seq), status: x.status as VehicleLeg['status'], departedAt: String(x.departed_at), arrivedAt: (x.arrived_at as string | null) ?? null, runNo: Number(x.run_no), direction: x.direction as ShuttleDirection, fromName: String(x.from_name), toName: String(x.to_name) })),
    events: ((r.events as Json[]) ?? []).map((x) => ({ kind: String(x.kind), at: String(x.at), actorRole: String(x.actor_role), reason: (x.reason as string | null) ?? null })),
  };
};
export type ActionResult = { state: SessionState; replayed: boolean; reversed: boolean; late: boolean };
export const toActionResult = (raw: unknown): ActionResult => {
  const r = (raw ?? {}) as Json;
  return { state: r.state as SessionState, replayed: r.replayed === true, reversed: r.reversed === true, late: r.late === true };
};

// ---- S4d: the staff requests board (migration 0080) and the decision / walk-in answers
export type BookingStatus = 'requested' | 'confirmed' | 'rejected' | 'cancelled' | 'expired' | 'no_show' | 'boarded' | 'completed';
export type BookingSource = 'request' | 'walk_in' | 'staff';
export type BoardBooking = {
  id: string; status: BookingStatus; source: BookingSource; seats: number; fromPos: number; toPos: number; fromName: string; toName: string;
  customerName: string | null; customerPhone: string | null; requestedAt: string; expiresAt: string | null; decidedAt: string | null; cancelledAt: string | null;
  decidedByName: string | null; cancelledByName: string | null; freeOnSpan: number; fits: boolean; canBoard: boolean; liveTickets: number;
};
export type BoardHop = { pos: number; fromName: string; toName: string; free: number; taken: number };
export type BoardRun = {
  runId: string; runNo: number; direction: ShuttleDirection; runStatus: 'planned' | 'active' | 'finished' | 'aborted'; sessionId: string; busState: SessionState;
  plate: string; driverName: string; capacity: number; currentPos: number; currentName: string; accepting: boolean; reason: string | null; firstPos: number | null;
  pending: number; hops: BoardHop[]; bookings: BoardBooking[];
};
export type RequestsBoard = {
  serviceDate: string; day: { id: string; status: DayStatus; serviceName: string; requestTtlMinutes: number; allowWalkIn: boolean } | null; runs: BoardRun[]; pending: number; canSeePhone: boolean;
};
const str = (v: unknown): string | null => (typeof v === 'string' ? v : null);
export const toBoardBooking = (raw: unknown): BoardBooking => {
  const b = (raw ?? {}) as Json;
  return {
    id: String(b.id), status: b.status as BookingStatus, source: (b.source as BookingSource) ?? 'request', seats: Number(b.seats), fromPos: Number(b.from_pos), toPos: Number(b.to_pos),
    fromName: String(b.from_name ?? ''), toName: String(b.to_name ?? ''), customerName: str(b.customer_name), customerPhone: str(b.customer_phone),
    requestedAt: String(b.requested_at), expiresAt: str(b.expires_at), decidedAt: str(b.decided_at), cancelledAt: str(b.cancelled_at),
    decidedByName: str(b.decided_by_name), cancelledByName: str(b.cancelled_by_name), freeOnSpan: Number(b.free_on_span ?? 0), fits: b.fits === true,
    canBoard: b.can_board === true, liveTickets: Number(b.live_tickets ?? 0),
  };
};
export const toRunBookings = (raw: unknown): BoardBooking[] => (Array.isArray(raw) ? raw.map(toBoardBooking) : []);
export const toRequestsBoard = (raw: unknown): RequestsBoard => {
  const r = (raw ?? {}) as Json;
  const d = r.day as Json | null;
  return {
    serviceDate: String(r.service_date ?? ''),
    day: d ? { id: String(d.id), status: d.status as DayStatus, serviceName: String(d.service_name ?? ''), requestTtlMinutes: Number(d.request_ttl_minutes ?? 20), allowWalkIn: d.allow_walk_in === true } : null,
    runs: ((r.runs as Json[]) ?? []).map((x) => ({
      runId: String(x.run_id), runNo: Number(x.run_no), direction: x.direction as ShuttleDirection, runStatus: x.run_status as BoardRun['runStatus'], sessionId: String(x.session_id),
      busState: x.bus_state as SessionState, plate: String(x.plate), driverName: String(x.driver_name), capacity: Number(x.capacity), currentPos: Number(x.current_pos),
      currentName: String(x.current_name ?? ''), accepting: x.accepting === true, reason: str(x.reason), firstPos: x.first_pos == null ? null : Number(x.first_pos),
      pending: Number(x.pending ?? 0),
      hops: ((x.hops as Json[]) ?? []).map((h) => ({ pos: Number(h.pos), fromName: String(h.from_name ?? ''), toName: String(h.to_name ?? ''), free: Number(h.free), taken: Number(h.taken) })),
      bookings: toRunBookings(x.bookings),
    })),
    pending: Number(r.pending ?? 0), canSeePhone: r.can_see_phone === true,
  };
};

/** shuttle_decide_booking / shuttle_cancel_booking: the outcome is a business answer (confirmed, no_capacity, already_processed ...), never an exception. */
export type DecisionResult = { outcome: string; bookingId: string; status: BookingStatus; replayed: boolean; decidedAt: string | null; decidedByName: string | null };
export const toDecisionResult = (raw: unknown): DecisionResult => {
  const r = (raw ?? {}) as Json;
  return { outcome: String(r.outcome), bookingId: String(r.booking_id), status: r.status as BookingStatus, replayed: r.replayed === true, decidedAt: str(r.decided_at), decidedByName: str(r.decided_by_name) };
};
/** shuttle_add_walk_in: confirmed (with the station names) or no_capacity (with the seats that are free). */
export type WalkInResult = { outcome: 'confirmed' | 'no_capacity'; bookingId: string | null; seats: number; toName: string | null; freeSeats: number | null; replayed: boolean };
export const toWalkInResult = (raw: unknown): WalkInResult => {
  const r = (raw ?? {}) as Json;
  return { outcome: r.outcome === 'no_capacity' ? 'no_capacity' : 'confirmed', bookingId: str(r.booking_id), seats: Number(r.seats ?? 0), toName: str(r.to_name), freeSeats: r.free_seats == null ? null : Number(r.free_seats), replayed: r.replayed === true };
};
