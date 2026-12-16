import { describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('@/lib/supabase/server', () => ({ createClient: async () => ({ rpc }) }));
import { loadTripSuggestionsAction } from './actions';

const u = '11111111-1111-4111-8111-111111111111';
const good = { trip_id: u, company_id: u, company_name: 'A', company_slug: 'a', route_id: u, origin_name: 'X', destination_name: 'Y', departure_at: '2026-12-20T07:00:00Z', arrival_at: '2026-12-20T09:00:00Z', price: 40, currency: 'EGP', capacity: 10, seats_available: 3, max_seats_per_booking: 4, timezone: 'Africa/Cairo', round_trip_price: null, return_options: 0, reason: 'route' };

describe('loadTripSuggestionsAction', () => {
  it('returns validated rows', async () => {
    rpc.mockResolvedValueOnce({ data: [good], error: null });
    const r = await loadTripSuggestionsAction();
    expect(r.ok && r.rows[0]?.reason).toBe('route');
  });
  it('fails closed on rpc error and on a malformed row', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'x' } });
    expect(await loadTripSuggestionsAction()).toEqual({ ok: false });
    rpc.mockResolvedValueOnce({ data: [{ ...good, reason: 'other' }], error: null });
    expect(await loadTripSuggestionsAction()).toEqual({ ok: false });
  });
});
