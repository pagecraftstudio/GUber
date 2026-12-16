import { describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('next/cache', () => ({ revalidatePath: vi.fn() }));
vi.mock('@/lib/auth/guards', () => ({ requireTenant: vi.fn(async () => ({})) }));
vi.mock('@/lib/supabase/server', () => ({ createClient: async () => ({ rpc }) }));
import { setShipmentStatusAction } from './shipments';

const id = '11111111-1111-4111-8111-111111111111';
describe('setShipmentStatusAction', () => {
  it('rejects bad input without calling the database', async () => {
    expect(await setShipmentStatusAction({ id: 'x', status: 'confirmed' })).toEqual({ ok: false });
    expect(await setShipmentStatusAction({ id, status: 'pending' })).toEqual({ ok: false });
    expect(rpc).not.toHaveBeenCalled();
  });
  it('passes only id and status; the database decides the rest', async () => {
    rpc.mockResolvedValueOnce({ data: 'confirmed', error: null });
    expect(await setShipmentStatusAction({ id, status: 'confirmed', companyId: 'evil' })).toEqual({ ok: true });
    expect(rpc).toHaveBeenCalledWith('set_bag_shipment_status', { p_id: id, p_status: 'confirmed' });
  });
  it('reports a database refusal', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'invalid shipment status change' } });
    expect(await setShipmentStatusAction({ id, status: 'delivered' })).toEqual({ ok: false });
  });
});
