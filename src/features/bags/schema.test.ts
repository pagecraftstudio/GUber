import { describe, expect, it } from 'vitest';
import { bagOnlyNeedsPrice, toBagSettings } from './schema';

describe('bags schema helpers', () => {
  it('bag-only needs a price', () => {
    expect(bagOnlyNeedsPrice({ bagOnlyEnabled: true, bagOnlyPrice: null })).toBe(false);
    expect(bagOnlyNeedsPrice({ bagOnlyEnabled: true, bagOnlyPrice: 0 })).toBe(true);
    expect(bagOnlyNeedsPrice({ bagOnlyEnabled: false, bagOnlyPrice: null })).toBe(true);
  });
  it('maps a numeric string price', () => {
    expect(toBagSettings({ bag_capacity: 4, max_bags_per_passenger: 2, bag_only_enabled: true, bag_only_price: '15.50' }).bagOnlyPrice).toBe(15.5);
  });
});

import { routeUpdateSchema } from '@/features/routes/schema';
import { tripUpdateSchema } from '@/features/trips/schema';
describe('bag fields on updates', () => {
  it('route and trip updates accept bag settings and refuse bag-only without a price', () => {
    expect(routeUpdateSchema.safeParse({ bagCapacity: 5, maxBagsPerPassenger: 2, bagOnlyEnabled: false, bagOnlyPrice: null }).success).toBe(true);
    expect(routeUpdateSchema.safeParse({ bagOnlyEnabled: true, bagOnlyPrice: null }).success).toBe(false);
    expect(tripUpdateSchema.safeParse({ bagOnlyEnabled: true, bagOnlyPrice: 20, bagCapacity: 3 }).success).toBe(true);
    expect(tripUpdateSchema.safeParse({ bagCapacity: -1 }).success).toBe(false);
    expect(tripUpdateSchema.safeParse({ companyId: 'x', bagCapacity: 1 }).success).toBe(false);
  });
});
