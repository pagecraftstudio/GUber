import { beforeEach, describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('@/lib/supabase/server', () => ({ createClient: async () => ({ rpc }) }));
import { loadTripCardInfoAction, loadTripStopsAction } from './actions';

const ID = '11111111-1111-4111-8111-111111111111';
beforeEach(() => rpc.mockReset());

describe('loadTripCardInfoAction', () => {
  it('maps rows by trip id and asks for each id once', async () => {
    rpc.mockResolvedValue({ data: [{ trip_id: ID, bus_make: 'Mercedes', bus_model: 'Tourismo', bus_year: 2022, driver_first_name: 'Ahmed', stop_count: 3 }], error: null });
    const r = await loadTripCardInfoAction([ID, ID]);
    expect(rpc).toHaveBeenCalledWith('public_trip_card_info', { p_trip_ids: [ID] });
    expect(r).toEqual({ ok: true, info: { [ID]: { busMake: 'Mercedes', busModel: 'Tourismo', busYear: 2022, driverFirstName: 'Ahmed', stopCount: 3 } } });
  });
  it('rejects bad input without calling the database', async () => {
    expect(await loadTripCardInfoAction(['nope'])).toEqual({ ok: false });
    expect(await loadTripCardInfoAction(Array.from({ length: 101 }, () => ID))).toEqual({ ok: false });
    expect(rpc).not.toHaveBeenCalled();
  });
  it('fails closed on a database error or an unexpected shape', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'x' } });
    expect(await loadTripCardInfoAction([ID])).toEqual({ ok: false });
    rpc.mockResolvedValueOnce({ data: [{ trip_id: ID, driver_full_name: 'Ahmed Ali' }], error: null });
    expect(await loadTripCardInfoAction([ID])).toEqual({ ok: false });
  });
});

describe('loadTripStopsAction', () => {
  it('returns ordered stops', async () => {
    rpc.mockResolvedValue({ data: [{ stop_id: ID, name: 'Gate 3', address: null, stop_order: 1, stop_type: 'pickup', offset_minutes: 0 }], error: null });
    expect(await loadTripStopsAction(ID)).toEqual({ ok: true, stops: [{ id: ID, name: 'Gate 3', address: null, order: 1, type: 'pickup', offsetMinutes: 0 }] });
  });
  it('adds bagOnly only when enabled, priced and with room', async () => {
    const card = { trip_id: ID, bus_make: null, bus_model: null, bus_year: null, driver_first_name: null, stop_count: 0 };
    rpc.mockImplementation(async (name: string) => name === 'public_trip_card_info' ? { data: [card], error: null }
      : { data: [{ trip_id: ID, bag_only_enabled: true, bag_only_price: '25.00', bags_left: 4 }], error: null });
    expect((await loadTripCardInfoAction([ID]) as { info: Record<string, { bagOnly?: unknown }> }).info[ID]!.bagOnly).toEqual({ price: 25, bagsLeft: 4 });
    rpc.mockImplementation(async (name: string) => name === 'public_trip_card_info' ? { data: [card], error: null }
      : { data: [{ trip_id: ID, bag_only_enabled: true, bag_only_price: '25.00', bags_left: 0 }], error: null });
    expect((await loadTripCardInfoAction([ID]) as { info: Record<string, { bagOnly?: unknown }> }).info[ID]!.bagOnly).toBeUndefined();
  });
  it('rejects a non-uuid', async () => { expect(await loadTripStopsAction('1; drop table')).toEqual({ ok: false }); expect(rpc).not.toHaveBeenCalled(); });
});
