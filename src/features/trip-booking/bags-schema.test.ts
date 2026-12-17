import { describe, expect, it } from 'vitest';
import { bookSchema } from '@/features/my-subscriptions/schema';
import { bookTripSchema } from './schema';

const ID = '00000000-0000-4000-8000-0000000000a1';
const TRIP = { tripId: ID, seats: 1, fullName: 'Mona', phone: '+201001234567', idempotencyKey: 'attempt-0001' };

describe('bags on the customer booking inputs', () => {
  it.each([
    ['trip booking', (b?: unknown) => bookTripSchema.safeParse({ ...TRIP, ...(b === undefined ? {} : { bags: b }) })],
    ['subscriber day booking', (b?: unknown) => bookSchema.safeParse({ subscriptionId: ID, outboundTripId: ID, ...(b === undefined ? {} : { bags: b }) })],
  ])('%s: defaults to 0 and bounds 0..50', (_n, parse) => {
    const none = parse();
    expect(none.success && none.data.bags).toBe(0);
    const three = parse(3);
    expect(three.success && three.data.bags).toBe(3);
    expect(parse(-1).success).toBe(false);
    expect(parse(51).success).toBe(false);
    expect(parse(1.5).success).toBe(false);
  });
});
