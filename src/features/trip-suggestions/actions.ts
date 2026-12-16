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

export interface RenewalNudge { subscriptionId: string; planName: string; companyName: string; validTo: string }
const renewable = z.array(z.object({ subscription_id: z.uuid() }));
const mine = z.array(z.object({ id: z.uuid(), plan_name: z.string(), company_name: z.string(), valid_to: z.string() }));

/** Signed in: the caller's own subscriptions that can be renewed right now. Reuses the same RPCs as /my-subscriptions, so the window rules stay in one place. */
export async function loadRenewalNudgesAction(): Promise<{ ok: true; nudges: RenewalNudge[] } | { ok: false }> {
  try {
    const db = await createClient();
    const [a, b] = await Promise.all([db.rpc('my_renewable_subscriptions'), db.rpc('my_route_subscriptions')]);
    if (a.error || b.error) return { ok: false };
    const can = new Set(renewable.parse(a.data ?? []).map((r) => r.subscription_id));
    return { ok: true, nudges: mine.parse(b.data ?? []).filter((s) => can.has(s.id)).map((s) => ({ subscriptionId: s.id, planName: s.plan_name, companyName: s.company_name, validTo: s.valid_to })) };
  } catch { return { ok: false }; }
}
