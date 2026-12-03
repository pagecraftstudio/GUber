import { z } from 'zod';

/**
 * One "Fast trips" card as public_shuttle_services (0096) returns it. Allow-list: zod strips every key not listed, so a column added to the RPC later
 * (a plate, a driver) is never rendered until it is added here on purpose. Stations only: there is no id, plate or driver in this shape.
 * Plain module (no server-only): the marketplace card list runs in the browser.
 */
export const fastTripBusSchema = z.object({
  state: z.enum(['ready', 'loading', 'arrived', 'in_transit']),
  station: z.string().nullable(),
  next_station: z.string().nullable(),
});
export const fastTripRowSchema = z.object({
  service_id: z.uuid(), company_id: z.uuid(), company_name: z.string(), company_slug: z.string(), service_name: z.string(),
  origin_name: z.string(), destination_name: z.string(),
  lowest_fare: z.union([z.number(), z.string().regex(/^\d+(\.\d+)?$/)]).nullable(), currency: z.string().length(3),
  running: z.boolean(), buses: z.array(fastTripBusSchema).max(20),
});
export type FastTripBus = z.infer<typeof fastTripBusSchema>;
export type FastTripRow = z.infer<typeof fastTripRowSchema>;

/** A malformed row is dropped, never fatal: one bad service must not blank the whole section. */
export const parseFastTrips = (data: unknown): FastTripRow[] =>
  (Array.isArray(data) ? data : []).flatMap((r) => { const p = fastTripRowSchema.safeParse(r); return p.success ? [p.data] : []; });

/** Where a visitor goes to ask for a seat: the platform's own page (it asks them to sign in first and brings them back). */
export const fastTripPath = (serviceId: string): string => `/my-bookings/shuttle/${encodeURIComponent(serviceId)}`;
