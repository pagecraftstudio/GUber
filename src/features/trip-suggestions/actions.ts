'use server';
import { z } from 'zod';
import { createClient } from '@/lib/supabase/server';
import type { PublicTripRow } from '@/ui/lib/real/customerBackend';

export type SuggestionReason = 'subscription' | 'route' | 'return';
export interface TripSuggestionRow extends PublicTripRow { reason: SuggestionReason }

const row = z.object({
  trip_id: z.uuid(), company_id: z.uuid(), company_name: z.string(), company_slug: z.string(), route_id: z.uuid(),
  origin_name: z.string(), destination_name: z.string(), departure_at: z.string(), arrival_at: z.string(),
  price: z.union([z.number(), z.string()]), currency: z.string(), capacity: z.number(), seats_available: z.number(),
  max_seats_per_booking: z.number(), timezone: z.string(),
  round_trip_price: z.union([z.number(), z.string()]).nullish(), return_options: z.number().nullish(),
  reason: z.enum(['subscription', 'route', 'return']),
});

/**
 * Signed-in only: up to 4 bookable trips picked from the caller's own booking history and active subscriptions
 * (my_trip_suggestions, 0112). The database derives the user from the session; nothing is passed in. Any failure means no strip.
 */
export async function loadTripSuggestionsAction(): Promise<{ ok: true; rows: TripSuggestionRow[] } | { ok: false }> {
  try {
    const { data, error } = await (await createClient()).rpc('my_trip_suggestions');
    if (error) return { ok: false };
    return { ok: true, rows: z.array(row).parse(data ?? []).map((r) => ({ ...r, round_trip_price: r.round_trip_price ?? null, return_options: r.return_options ?? undefined })) };
  } catch { return { ok: false }; }
}
