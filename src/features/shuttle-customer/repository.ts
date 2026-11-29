import type { SupabaseClient } from '@supabase/supabase-js';
import { mapDbError } from '@/lib/db/map-error';
import type { CancelMineInput, RequestInput } from './schema';
import { toAvailability, toCancelAnswer, toMyShuttleBooking, toMyShuttleBookings, toShuttleTickets, type Availability, type CancelAnswer, type MyShuttleBooking, type ShuttleProfile, type ShuttleTicket } from './types';

export type CustomerDb = { db: SupabaseClient; userId: string };
async function rpc(c: CustomerDb, fn: string, args: Record<string, unknown>): Promise<unknown> {
  const { data, error } = await c.db.rpc(fn, args);
  if (error) throw mapDbError(error);
  return data;
}

/** Every read and write goes through the customer RPCs of 0078 / 0079: they derive the customer from auth.uid() and answer "not found" for anything that is not theirs. */
export type CustomerShuttleRepository = {
  availability(c: CustomerDb, serviceId: string): Promise<Availability>;
  request(c: CustomerDb, i: RequestInput): Promise<MyShuttleBooking>;
  mine(c: CustomerDb, limit: number): Promise<MyShuttleBooking[]>;
  cancel(c: CustomerDb, i: CancelMineInput): Promise<CancelAnswer>;
  tickets(c: CustomerDb, bookingId: string): Promise<ShuttleTicket[]>;
  profile(c: CustomerDb): Promise<ShuttleProfile>;
};

export const customerShuttleRepository: CustomerShuttleRepository = {
  async availability(c, serviceId) { return toAvailability(await rpc(c, 'shuttle_run_availability', { p_service_id: serviceId, p_date: null })); },
  async request(c, i) {
    return toMyShuttleBooking(await rpc(c, 'shuttle_request_booking', { p_run_id: i.runId, p_from_pos: i.fromPos, p_to_pos: i.toPos, p_seats: i.seats, p_full_name: i.fullName, p_phone: i.phone, p_key: i.key }));
  },
  async mine(c, limit) { return toMyShuttleBookings(await rpc(c, 'shuttle_my_bookings', { p_limit: limit })); },
  async cancel(c, i) { return toCancelAnswer(await rpc(c, 'shuttle_cancel_my_booking', { p_booking_id: i.bookingId, p_key: i.key })); },
  async tickets(c, bookingId) { return toShuttleTickets(await rpc(c, 'shuttle_my_ticket_qr', { p_booking_id: bookingId })); },
  async profile(c) {
    const { data, error } = await c.db.from('profiles').select('full_name,phone').eq('id', c.userId).maybeSingle(); // own row only (RLS)
    if (error) throw mapDbError(error);
    return { fullName: (data?.full_name as string | undefined) ?? '', phone: (data?.phone as string | null | undefined) ?? null };
  },
};
