'use server';
import { z } from 'zod';
import { createClient } from '@/lib/supabase/server';

export interface TripCardInfo { busMake: string | null; busModel: string | null; busYear: number | null; driverFirstName: string | null; stopCount: number; /** Set only when the company takes bag-only requests for this trip. */ bagOnly?: { price: number; bagsLeft: number } }
export interface TripStopInfo { id: string; name: string; address: string | null; order: number; type: 'pickup' | 'dropoff' | 'both'; offsetMinutes: number }

const ids = z.array(z.uuid()).max(100);
const infoRow = z.object({
  trip_id: z.uuid(), bus_make: z.string().nullable(), bus_model: z.string().nullable(), bus_year: z.number().int().nullable(),
  driver_first_name: z.string().nullable(), stop_count: z.number().int(),
});
const bagRow = z.object({ trip_id: z.uuid(), bag_only_enabled: z.boolean(), bag_only_price: z.union([z.number(), z.string()]).nullable(), bags_left: z.number().int() });
const stopRow = z.object({
  stop_id: z.uuid(), name: z.string(), address: z.string().nullable(), stop_order: z.number().int(),
  stop_type: z.enum(['pickup', 'dropoff', 'both']), offset_minutes: z.number().int(),
});

/**
 * Public (the marketplace is public). The database decides which trips are visible and returns only bus make/model/year, the driver's first name
 * and the stop count (public_trip_card_info, 0110). A failure means a card without the extra lines, never an error on the marketplace.
 */
export async function loadTripCardInfoAction(input: unknown): Promise<{ ok: true; info: Record<string, TripCardInfo> } | { ok: false }> {
  const parsed = ids.safeParse(input);
  if (!parsed.success) return { ok: false };
  if (parsed.data.length === 0) return { ok: true, info: {} };
  try {
    const db = await createClient(), tripIds = [...new Set(parsed.data)];
    const [{ data, error }, bags] = await Promise.all([db.rpc('public_trip_card_info', { p_trip_ids: tripIds }), db.rpc('public_trip_bag_info', { p_trip_ids: tripIds })]);
    if (error) return { ok: false };
    const rows = z.array(infoRow).parse(data ?? []);
    // A bag lookup failure only hides the bags button; it never breaks the card.
    const bagOnly = new Map((bags.error ? [] : z.array(bagRow).safeParse(bags.data ?? []).data ?? []).filter((b) => b.bag_only_enabled && b.bag_only_price !== null && b.bags_left > 0).map((b) => [b.trip_id, { price: Number(b.bag_only_price), bagsLeft: b.bags_left }]));
    return { ok: true, info: Object.fromEntries(rows.map((r) => [r.trip_id, { busMake: r.bus_make, busModel: r.bus_model, busYear: r.bus_year, driverFirstName: r.driver_first_name, stopCount: r.stop_count, ...(bagOnly.has(r.trip_id) ? { bagOnly: bagOnly.get(r.trip_id) } : {}) }])) };
  } catch { return { ok: false }; }
}

/** Public: the stops of one visible trip, in order, with each stop's minutes after departure. Same gate as the booking form's stop picker. */
export async function loadTripStopsAction(tripId: unknown): Promise<{ ok: true; stops: TripStopInfo[] } | { ok: false }> {
  const parsed = z.uuid().safeParse(tripId);
  if (!parsed.success) return { ok: false };
  try {
    const { data, error } = await (await createClient()).rpc('public_trip_stops', { p_trip_id: parsed.data });
    if (error) return { ok: false };
    const rows = z.array(stopRow).parse(data ?? []);
    return { ok: true, stops: rows.map((r) => ({ id: r.stop_id, name: r.name, address: r.address, order: r.stop_order, type: r.stop_type, offsetMinutes: r.offset_minutes })) };
  } catch { return { ok: false }; }
}
