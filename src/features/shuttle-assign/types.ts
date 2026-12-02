/** Answers of the S7 RPCs (migrations 0089-0091). Mappers use safe defaults: a missing field never crashes a screen; an outcome this build does not know becomes `unknown`. */
type Json = Record<string, unknown>;
const obj = (v: unknown): Json => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Json) : {});
const arr = (v: unknown): Json[] => (Array.isArray(v) ? v.map(obj) : []);
const str = (v: unknown): string => (typeof v === 'string' ? v : '');
const num = (v: unknown): number => (Number.isFinite(Number(v)) && v !== null && v !== '' ? Number(v) : 0);
const pick = <T extends string>(v: unknown, all: readonly T[]): T | 'unknown' => (typeof v === 'string' && (all as readonly string[]).includes(v) ? (v as T) : 'unknown');

/** shuttle_replace_driver: no business outcome, success or an error. */
export type DriverSwapAnswer = { sessionId: string; oldDriverId: string; newDriverId: string; replayed: boolean };
export const toDriverSwap = (raw: unknown): DriverSwapAnswer => {
  const r = obj(raw);
  return { sessionId: str(r.session_id), oldDriverId: str(r.old_driver_id), newDriverId: str(r.new_driver_id), replayed: r.replayed === true };
};

/** shuttle_replace_vehicle (at a station) and shuttle_resume_after_halt (on the road) answer in the same shape. */
export const SWAP_OUTCOMES = ['replaced', 'no_capacity', 'already_replaced'] as const;
export type OverloadedBooking = { bookingId: string; seats: number; fromPos: number; toPos: number; status: string };
export type SwapAnswer = {
  outcome: (typeof SWAP_OUTCOMES)[number] | 'unknown'; oldSessionId: string; newSessionId: string | null; newCapacity: number;
  overloadedSegments: number[]; overloadedBookings: OverloadedBooking[]; affectedBookings: number; replayed: boolean;
};
export const toSwap = (raw: unknown): SwapAnswer => {
  const r = obj(raw);
  return {
    outcome: pick(r.outcome, SWAP_OUTCOMES), oldSessionId: str(r.old_session_id), newSessionId: str(r.new_session_id) || null, newCapacity: num(r.new_capacity ?? r.capacity),
    overloadedSegments: (Array.isArray(r.overloaded_segments) ? r.overloaded_segments : []).map(num),
    overloadedBookings: arr(r.overloaded_bookings).map((b) => ({ bookingId: str(b.booking_id), seats: num(b.seats), fromPos: num(b.from_pos), toPos: num(b.to_pos), status: str(b.status) })),
    affectedBookings: num(r.affected_bookings), replayed: r.replayed === true,
  };
};

/** shuttle_emergency_halt. */
export const HALT_OUTCOMES = ['halted', 'already_halted', 'not_in_transit'] as const;
export type HaltAnswer = { outcome: (typeof HALT_OUTCOMES)[number] | 'unknown'; sessionId: string; state: string; aboard: number; replayed: boolean };
export const toHalt = (raw: unknown): HaltAnswer => {
  const r = obj(raw);
  return { outcome: pick(r.outcome, HALT_OUTCOMES), sessionId: str(r.session_id), state: str(r.state), aboard: num(r.aboard), replayed: r.replayed === true };
};

/** shuttle_move_booking. Another day or another direction is an ERROR (22023), not an outcome. */
export const MOVE_OUTCOMES = ['moved', 'already_there', 'not_confirmed', 'run_closed', 'too_late', 'no_capacity'] as const;
export type MoveAnswer = { outcome: (typeof MOVE_OUTCOMES)[number] | 'unknown'; bookingId: string; overloadedSegments: number[]; replayed: boolean };
export const toMove = (raw: unknown): MoveAnswer => {
  const r = obj(raw);
  return { outcome: pick(r.outcome, MOVE_OUTCOMES), bookingId: str(r.booking_id), overloadedSegments: (Array.isArray(r.overloaded_segments) ? r.overloaded_segments : []).map(num), replayed: r.replayed === true };
};

/** Read side, straight from the tables through the tenant select policy (shuttle.read). */
export type AssignmentRow = { id: string; sessionId: string; plate: string; driverName: string; from: string; to: string | null; reason: string };
export type AssignmentDbRow = { id: string; session_id: string; vehicle_id: string; driver_id: string; effective_from: string; effective_to: string | null; reason: string };
export const ASSIGNMENT_SELECT = 'id, session_id, vehicle_id, driver_id, effective_from, effective_to, reason';
