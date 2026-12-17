import { describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('@/lib/auth/guards', () => ({ requireCustomer: vi.fn(async () => ({ userId: 'u' })) }));
vi.mock('@/lib/supabase/server', () => ({ createClient: async () => ({ rpc }) }));
vi.mock('next/cache', () => ({ revalidatePath: vi.fn() }));

import { cancelMyBagShipmentAction } from './my-bags';

describe('cancelMyBagShipmentAction', () => {
  it('rejects a non-uuid without calling the database', async () => {
    expect(await cancelMyBagShipmentAction('nope')).toEqual({ ok: false });
    expect(rpc).not.toHaveBeenCalled();
  });
  it('calls the cancel rpc and reports success', async () => {
    rpc.mockResolvedValueOnce({ error: null });
    const id = '11111111-1111-4111-8111-111111111111';
    expect(await cancelMyBagShipmentAction(id)).toEqual({ ok: true });
    expect(rpc).toHaveBeenCalledWith('cancel_my_bag_shipment', { p_id: id });
  });
  it('reports failure when the database refuses (not pending / not yours)', async () => {
    rpc.mockResolvedValueOnce({ error: { message: 'x' } });
    expect(await cancelMyBagShipmentAction('11111111-1111-4111-8111-111111111111')).toEqual({ ok: false });
  });
});
