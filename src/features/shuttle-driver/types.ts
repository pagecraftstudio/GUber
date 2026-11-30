import type { SessionState } from '@/features/shuttle/types';

/** What the driver's screens read. Mappers use safe defaults: a missing field never crashes a screen and never invents a permission. */
type Json = Record<string, unknown>;
const obj = (v: unknown): Json => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Json) : {});
const arr = (v: unknown): Json[] => (Array.isArray(v) ? v.map(obj) : []);
const str = (v: unknown): string => (typeof v === 'string' ? v : '');
const strOrNull = (v: unknown): string | null => (typeof v === 'string' ? v : null);
const num = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) ? v : 0);
const numOrNull = (v: unknown): number | null => (typeof v === 'number' && Number.isFinite(v) ? v : null);

// ---- the driver's live sessions (0085)
export type DriverSession = {
  sessionId: string; state: SessionState; pos: number | null; busLabel: string; serviceName: string; companyName: string;
  direction: string | null; runId: string | null; capacity: number;
};
export const toDriverSessions = (raw: unknown): DriverSession[] =>
  (Array.isArray(raw) ? raw : []).map(obj).filter((r) => str(r.session_id) !== '').map((r) => ({
    sessionId: str(r.session_id), state: str(r.state) as SessionState, pos: numOrNull(r.pos), busLabel: str(r.bus_label), serviceName: str(r.service_name),
    companyName: str(r.company_name), direction: strOrNull(r.direction), runId: strOrNull(r.run_id), capacity: num(r.capacity),
  }));

// ---- the manifest (0083)
export type ManifestAboard = { boardingId: string; bookingId: string; ticketIndex: number; name: string; fromPos: number; toPos: number; fromName: string; toName: string; dueHere: boolean };
export type ManifestBoardingHere = { bookingId: string; name: string; seats: number; boardedSeats: number; toPos: number; toName: string };
export type Manifest = {
  session: { id: string; state: SessionState; pos: number | null; capacity: number; runId: string | null; direction: string | null; stationName: string | null; isLastStation: boolean };
  aboard: ManifestAboard[]; aboardCount: number; boardingHere: ManifestBoardingHere[];
  alightingByStation: { pos: number; name: string; seats: number }[]; freeAhead: { fromPos: number; toPos: number; toName: string; free: number }[];
};
export const toManifest = (raw: unknown): Manifest => {
  const r = obj(raw); const s = obj(r.session);
  const aboard = arr(r.aboard).map((a) => ({
    boardingId: str(a.boarding_id), bookingId: str(a.booking_id), ticketIndex: num(a.ticket_index), name: str(a.name), fromPos: num(a.from_pos), toPos: num(a.to_pos),
    fromName: str(a.from_name), toName: str(a.to_name), dueHere: a.due_here === true,
  }));
  return {
    session: { id: str(s.id), state: str(s.state) as SessionState, pos: numOrNull(s.pos), capacity: num(s.capacity), runId: strOrNull(s.run_id), direction: strOrNull(s.direction), stationName: strOrNull(s.station_name), isLastStation: s.is_last_station === true },
    aboard, aboardCount: typeof r.aboard_count === 'number' ? r.aboard_count : aboard.length,
    boardingHere: arr(r.boarding_here).map((b) => ({ bookingId: str(b.booking_id), name: str(b.name), seats: num(b.seats), boardedSeats: num(b.boarded_seats), toPos: num(b.to_pos), toName: str(b.to_name) })),
    alightingByStation: arr(r.alighting_by_station).map((a) => ({ pos: num(a.pos), name: str(a.name), seats: num(a.seats) })),
    freeAhead: arr(r.free_ahead).map((f) => ({ fromPos: num(f.from_pos), toPos: num(f.to_pos), toName: str(f.to_name), free: num(f.free) })),
  };
};

// ---- boarding (0082). A business answer is an outcome, not an error; an outcome this build does not know becomes `unknown` (the screen shows a generic refusal).
export const BOARD_OUTCOMES = ['boarded', 'already_boarded', 'invalid_ticket', 'ticket_void', 'wrong_run', 'day_closed', 'not_loading', 'loading_closed', 'wrong_station', 'booking_not_found', 'not_walk_in'] as const;
export type BoardOutcome = (typeof BOARD_OUTCOMES)[number] | 'unknown';
export type BoardAnswer = {
  outcome: BoardOutcome; state: string | null; expectedPos: number | null; expectedName: string | null; herePos: number | null; bookingId: string | null;
  ticketIndex: number | null; seats: number | null; boardedSeats: number | null; complete: boolean; boardedAt: string | null; passenger: string | null; replayed: boolean;
};
export const toBoardAnswer = (raw: unknown): BoardAnswer => {
  const r = obj(raw); const o = str(r.outcome);
  return {
    outcome: (BOARD_OUTCOMES as readonly string[]).includes(o) ? (o as BoardOutcome) : 'unknown', state: strOrNull(r.state), expectedPos: numOrNull(r.expected_pos),
    expectedName: strOrNull(r.expected_name), herePos: numOrNull(r.here_pos), bookingId: strOrNull(r.booking_id), ticketIndex: numOrNull(r.ticket_index),
    seats: numOrNull(r.seats), boardedSeats: numOrNull(r.boarded_seats), complete: r.complete === true, boardedAt: strOrNull(r.boarded_at), passenger: strOrNull(r.passenger), replayed: r.replayed === true,
  };
};

// ---- alight / close aboard / void (0083, 0084)
export type AlightAnswer = { sessionId: string; pos: number | null; outcome: 'alighted' | 'nothing_to_alight'; alighted: number; completedBookings: number; stillDue: number; replayed: boolean };
export const toAlightAnswer = (raw: unknown): AlightAnswer => {
  const r = obj(raw);
  return { sessionId: str(r.session_id), pos: numOrNull(r.pos), outcome: r.outcome === 'alighted' ? 'alighted' : 'nothing_to_alight', alighted: num(r.alighted), completedBookings: num(r.completed_bookings), stillDue: num(r.still_due), replayed: r.replayed === true };
};
export type CloseAboardAnswer = { sessionId: string; outcome: 'closed' | 'nothing_to_alight'; alighted: number; completedBookings: number; replayed: boolean };
export const toCloseAboardAnswer = (raw: unknown): CloseAboardAnswer => {
  const r = obj(raw);
  return { sessionId: str(r.session_id), outcome: r.outcome === 'closed' ? 'closed' : 'nothing_to_alight', alighted: num(r.alighted), completedBookings: num(r.completed_bookings), replayed: r.replayed === true };
};
export type VoidAnswer = { sessionId: string; boardingId: string; bookingId: string; bookingEndedAs: 'no_show' | 'completed' | null; voidedUnscannedTickets: number; replayed: boolean };
export const toVoidAnswer = (raw: unknown): VoidAnswer => {
  const r = obj(raw); const e = str(r.booking_ended_as);
  return { sessionId: str(r.session_id), boardingId: str(r.boarding_id), bookingId: str(r.booking_id), bookingEndedAs: e === 'no_show' || e === 'completed' ? e : null, voidedUnscannedTickets: num(r.voided_unscanned_tickets), replayed: r.replayed === true };
};

// ---- identity card (0084). The phone is never part of it.
export type IdentityCard = {
  verdict: string; kind: 'qr' | 'masar_id' | 'unknown'; verified: boolean; student: { name: string | null; masarId: string } | null;
  booking: { bookingId: string; status: string; seats: number; boardedSeats: number; validSeats: number; fromName: string; toName: string } | null;
};
export const toIdentityCard = (raw: unknown): IdentityCard => {
  const r = obj(raw); const st = r.student && typeof r.student === 'object' ? obj(r.student) : null; const b = r.booking && typeof r.booking === 'object' ? obj(r.booking) : null;
  const k = str(r.kind);
  return {
    verdict: str(r.verdict) || 'unknown', kind: k === 'qr' || k === 'masar_id' ? k : 'unknown', verified: r.verified === true,
    student: st ? { name: strOrNull(st.name), masarId: str(st.masar_id) } : null,
    booking: b ? { bookingId: str(b.booking_id), status: str(b.status), seats: num(b.seats), boardedSeats: num(b.boarded_seats), validSeats: num(b.valid_seats), fromName: str(b.from_name), toName: str(b.to_name) } : null,
  };
};
