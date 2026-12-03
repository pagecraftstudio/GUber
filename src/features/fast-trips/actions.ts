'use server';
import { getFastTrips } from './data';
import type { FastTripRow } from './schema';

export type FastTripsResult = { ok: true; rows: FastTripRow[] } | { ok: false };

/** Public (the marketplace is public). Takes NO input: there is nothing a caller can steer. A failed read means no section, never an error page. */
export async function loadFastTripsAction(): Promise<FastTripsResult> {
  try { return { ok: true, rows: await getFastTrips() }; } catch { return { ok: false }; }
}
