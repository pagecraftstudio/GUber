type Json = Record<string, unknown>;
const str = (v: unknown): string | null => (typeof v === 'string' ? v : null);

/** Customer-side view of the continuous shuttle (migration 0078 / 0079). Only public-safe fields: no plates, no driver names, no other customers. */
export type CustomerBookingStatus = 'requested' | 'confirmed' | 'rejected' | 'cancelled' | 'expired' | 'no_show' | 'boarded' | 'completed';
export type AvailabilityStation = { pos: number; name: string; canBoard: boolean; freeAfter: number | null };
export type AvailabilityRun = { runId: string; runNo: number; accepting: boolean; reason: string | null; firstPos: number | null; currentName: string; busState: string; capacity: number; stations: AvailabilityStation[] };
export type Availability = { day: { id: string; serviceDate: string; serviceName: string; maxSeatsPerRequest: number; requestTtlMinutes: number } | null; runs: AvailabilityRun[] };

export const toAvailability = (raw: unknown): Availability => {
  const r = (raw ?? {}) as Json;
  const d = r.day as Json | null;
  return {
    day: d ? { id: String(d.id), serviceDate: String(d.service_date), serviceName: String(d.service_name ?? ''), maxSeatsPerRequest: Number(d.max_seats_per_request ?? 4), requestTtlMinutes: Number(d.request_ttl_minutes ?? 20) } : null,
    runs: ((r.runs as Json[]) ?? []).map((x) => ({
      runId: String(x.run_id), runNo: Number(x.run_no), accepting: x.accepting === true, reason: str(x.reason), firstPos: x.first_pos == null ? null : Number(x.first_pos),
      currentName: String(x.current_name ?? ''), busState: String(x.bus_state ?? ''), capacity: Number(x.capacity ?? 0),
      stations: ((x.stations as Json[]) ?? []).map((s) => ({ pos: Number(s.pos), name: String(s.name ?? ''), canBoard: s.can_board === true, freeAfter: s.free_after == null ? null : Number(s.free_after) })),
    })),
  };
};

export type MyShuttleBooking = {
  bookingId: string; status: CustomerBookingStatus; seats: number; runId: string; runNo: number; fromPos: number; toPos: number; fromName: string; toName: string;
  serviceName: string; serviceDate: string; requestedAt: string; expiresAt: string | null; decidedAt: string | null; cancelledAt: string | null; replayed: boolean;
};
export const toMyShuttleBooking = (raw: unknown): MyShuttleBooking => {
  const b = (raw ?? {}) as Json;
  return {
    bookingId: String(b.booking_id), status: b.status as CustomerBookingStatus, seats: Number(b.seats), runId: String(b.run_id), runNo: Number(b.run_no), fromPos: Number(b.from_pos), toPos: Number(b.to_pos),
    fromName: String(b.from_name ?? ''), toName: String(b.to_name ?? ''), serviceName: String(b.service_name ?? ''), serviceDate: String(b.service_date ?? ''),
    requestedAt: String(b.requested_at), expiresAt: str(b.expires_at), decidedAt: str(b.decided_at), cancelledAt: str(b.cancelled_at), replayed: b.replayed === true,
  };
};
export const toMyShuttleBookings = (raw: unknown): MyShuttleBooking[] => (Array.isArray(raw) ? raw.map(toMyShuttleBooking) : []);

/** shuttle_cancel_my_booking: `cancelled`, or `already_processed` when the booking was no longer cancellable (boarded, expired ...). */
export type CancelAnswer = { outcome: 'cancelled' | 'already_processed'; bookingId: string; status: CustomerBookingStatus };
export const toCancelAnswer = (raw: unknown): CancelAnswer => {
  const r = (raw ?? {}) as Json;
  return { outcome: r.outcome === 'cancelled' ? 'cancelled' : 'already_processed', bookingId: String(r.booking_id), status: r.status as CustomerBookingStatus };
};

/** One seat's ticket. `payload` is a fresh one-time-issued token (the database keeps only a hash); null once that seat boarded. */
export type ShuttleTicket = { ticketId: string; index: number; status: 'valid' | 'boarded'; payload: string | null };
export const toShuttleTickets = (raw: unknown): ShuttleTicket[] =>
  (Array.isArray(raw) ? (raw as Json[]) : []).map((t) => ({ ticketId: String(t.ticket_id), index: Number(t.ticket_index), status: t.status === 'boarded' ? 'boarded' : 'valid', payload: str(t.qr_payload) }));

export type ShuttleProfile = { fullName: string; phone: string | null };
