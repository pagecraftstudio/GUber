import { z } from 'zod';
import { moneySchema } from '@/lib/validation/common';

/** Bag settings, the same on a route (defaults) and on a trip (own values). Zero capacity means bags are blocked. */
export const bagFields = {
  bagCapacity: z.number().int().min(0).max(500),
  maxBagsPerPassenger: z.number().int().min(0).max(20),
  bagOnlyEnabled: z.boolean(),
  bagOnlyPrice: moneySchema.nullable(),
};

/** Bag-only transport needs a price (the database checks it too). */
export const bagOnlyNeedsPrice = (v: { bagOnlyEnabled?: boolean; bagOnlyPrice?: number | null }) => !v.bagOnlyEnabled || (v.bagOnlyPrice !== null && v.bagOnlyPrice !== undefined);
export const BAG_PRICE_ISSUE: { path: string[]; message: string } = { path: ['bagOnlyPrice'], message: 'required' };

export interface BagSettings { bagCapacity: number; maxBagsPerPassenger: number; bagOnlyEnabled: boolean; bagOnlyPrice: number | null }
export const BAG_COLUMNS = { bagCapacity: 'bag_capacity', maxBagsPerPassenger: 'max_bags_per_passenger', bagOnlyEnabled: 'bag_only_enabled', bagOnlyPrice: 'bag_only_price' } as const;
export type BagRow = { bag_capacity: number; max_bags_per_passenger: number; bag_only_enabled: boolean; bag_only_price: number | string | null };
export const toBagSettings = (r: BagRow): BagSettings => ({
  bagCapacity: r.bag_capacity, maxBagsPerPassenger: r.max_bags_per_passenger, bagOnlyEnabled: r.bag_only_enabled,
  bagOnlyPrice: r.bag_only_price === null ? null : Number(r.bag_only_price),
});
