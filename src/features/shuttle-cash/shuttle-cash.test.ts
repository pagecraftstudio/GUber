import { describe, expect, it, vi } from 'vitest';
import { tenantCtx } from '@/test/helpers';
import { shuttleCashRepository, type ShuttleCashRepository } from './repository';
import { collectSchema, unpaidQuerySchema, voidPaymentSchema } from './schema';
import { makeShuttleCashService } from './service';
import { toDriverCash, toPaymentAnswer, toUnpaid } from './types';

const B = '00000000-0000-4000-8000-000000008901';
const P = '00000000-0000-4000-8000-000000008902';
const S = '00000000-0000-4000-8000-000000008903';
const COLLECT = { bookingId: B, amount: 12.5, method: 'cash' as const, key: 'k1' };

const repo = (): ShuttleCashRepository => ({
  collect: vi.fn(async () => toPaymentAnswer({})), collectLate: vi.fn(async () => toPaymentAnswer({})), voidPayment: vi.fn(async () => toPaymentAnswer({})), unpaid: vi.fn(async () => toUnpaid({})),
  driverCash: vi.fn(async () => toDriverCash({})), recentPayments: vi.fn(async () => []),
});

describe('permission matrix', () => {
  const driver = tenantCtx(['shuttle.drive']);
  const cashier = tenantCtx(['shuttle.cash']);
  const manager = tenantCtx(['shuttle.cash', 'shuttle.config']);
  const nobody = tenantCtx(['shuttle.read']);

  it('driver and cashier can collect; a reader cannot', async () => {
    const r = repo(); const s = makeShuttleCashService(r);
    await s.collect(driver, COLLECT); await s.collect(cashier, COLLECT);
    expect(r.collect).toHaveBeenCalledTimes(2);
    await expect(s.collect(nobody, COLLECT)).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.collect).toHaveBeenCalledTimes(2);
  });
  it('a late payment is office only: the driver is refused, the cashier passes, override is ignored', async () => {
    const r = repo(); const s = makeShuttleCashService(r);
    await expect(s.collectLate(driver, COLLECT)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.collectLate(nobody, COLLECT)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.collectLate(cashier, { ...COLLECT, override: true })).rejects.toMatchObject({ code: 'forbidden' });
    await s.collectLate(cashier, COLLECT);
    expect(r.collectLate).toHaveBeenCalledTimes(1);
    expect((r.collectLate as ReturnType<typeof vi.fn>).mock.calls[0]![1]).not.toHaveProperty('override', true);
    expect(toPaymentAnswer({ outcome: 'no_open_day' }).outcome).toBe('no_open_day');
  });
  it('only shuttle.config may override over-collection', async () => {
    const r = repo(); const s = makeShuttleCashService(r);
    await expect(s.collect(driver, { ...COLLECT, override: true })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.collect(cashier, { ...COLLECT, override: true })).rejects.toMatchObject({ code: 'forbidden' });
    await s.collect(manager, { ...COLLECT, override: true });
    expect(r.collect).toHaveBeenCalledTimes(1);
  });
  it('void is a manager decision, never the driver or the cashier', async () => {
    const r = repo(); const s = makeShuttleCashService(r);
    for (const c of [driver, cashier]) await expect(s.voidPayment(c, { paymentId: P, reason: 'wrong booking', key: 'k' })).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.voidPayment).not.toHaveBeenCalled();
    await s.voidPayment(manager, { paymentId: P, reason: 'wrong booking', key: 'k' });
    expect(r.voidPayment).toHaveBeenCalledTimes(1);
  });
  it('office reads need shuttle.cash; the driver list needs drive or operate', async () => {
    const r = repo(); const s = makeShuttleCashService(r);
    await expect(s.unpaid(driver, { serviceId: S })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.recentPayments(driver)).rejects.toMatchObject({ code: 'forbidden' });
    await s.unpaid(cashier, { serviceId: S }); await s.recentPayments(cashier);
    await s.driverCash(driver, S); await s.driverCash(tenantCtx(['shuttle.operate']), S);
    await expect(s.driverCash(cashier, S)).rejects.toMatchObject({ code: 'forbidden' });
  });
  it('validates after authorizing, before the repository', async () => {
    const r = repo(); const s = makeShuttleCashService(r);
    await expect(s.collect(cashier, { ...COLLECT, amount: 0 })).rejects.toMatchObject({ code: 'validation' });
    expect(r.collect).not.toHaveBeenCalled();
  });
});

describe('schemas', () => {
  it('collect: positive, two decimals, known method, no smuggled company id', () => {
    expect(collectSchema.safeParse(COLLECT).success).toBe(true);
    for (const bad of [{ amount: 0 }, { amount: -1 }, { amount: 1.234 }, { amount: 100001 }, { method: 'card' }, { key: '' }, { bookingId: 'x' }, { companyId: B }]) {
      expect(collectSchema.safeParse({ ...COLLECT, ...bad }).success, JSON.stringify(bad)).toBe(false);
    }
  });
  it('void: reason 3..300 required', () => {
    expect(voidPaymentSchema.safeParse({ paymentId: P, reason: 'ab', key: 'k' }).success).toBe(false);
    expect(voidPaymentSchema.safeParse({ paymentId: P, reason: 'typed twice', key: 'k' }).success).toBe(true);
  });
  it('unpaid query: optional date, strict', () => {
    expect(unpaidQuerySchema.safeParse({ serviceId: S, date: '2026-12-01' }).success).toBe(true);
    expect(unpaidQuerySchema.safeParse({ serviceId: S, date: 'today' }).success).toBe(false);
  });
});

describe('repository calls the 0088 RPCs with their exact parameter names', () => {
  const ctx = () => { const rpc = vi.fn(async () => ({ data: {}, error: null })); return { rpc, c: { ...tenantCtx(['shuttle.cash']), db: { rpc } } as never }; };
  it('collect', async () => {
    const { rpc, c } = ctx(); await shuttleCashRepository.collect(c, { ...COLLECT, override: true });
    expect(rpc).toHaveBeenCalledWith('shuttle_collect_payment', { p_booking_id: B, p_amount: 12.5, p_method: 'cash', p_key: 'k1', p_override: true });
  });
  it('collect defaults override to false', async () => {
    const { rpc, c } = ctx(); await shuttleCashRepository.collect(c, COLLECT);
    expect(rpc).toHaveBeenCalledWith('shuttle_collect_payment', expect.objectContaining({ p_override: false }));
  });
  it('void, unpaid, driver cash', async () => {
    const { rpc, c } = ctx();
    await shuttleCashRepository.voidPayment(c, { paymentId: P, reason: 'wrong booking', key: 'k' });
    await shuttleCashRepository.unpaid(c, { serviceId: S });
    await shuttleCashRepository.driverCash(c, S);
    expect(rpc).toHaveBeenNthCalledWith(1, 'shuttle_void_payment', { p_payment_id: P, p_reason: 'wrong booking', p_key: 'k' });
    expect(rpc).toHaveBeenNthCalledWith(2, 'shuttle_unpaid', { p_service_id: S, p_date: null });
    expect(rpc).toHaveBeenNthCalledWith(3, 'shuttle_driver_cash', { p_session: S });
  });
});

describe('mappers', () => {
  it('collect answer, replay, void id', () => {
    expect(toPaymentAnswer({ outcome: 'collected', payment_id: P, amount: 5, method: 'cash', due: 10, collected: 5, balance: 5, replayed: true })).toMatchObject({ outcome: 'collected', paymentId: P, balance: 5, replayed: true });
    expect(toPaymentAnswer({ outcome: 'voided', void_id: P, balance: 10 })).toMatchObject({ outcome: 'voided', paymentId: P });
  });
  it('an unknown outcome becomes `unknown`, garbage never throws', () => {
    expect(toPaymentAnswer({ outcome: 'brand_new' }).outcome).toBe('unknown');
    expect(toPaymentAnswer(null).outcome).toBe('unknown');
    expect(toUnpaid(null).unpaid).toEqual([]);
    expect(toDriverCash('x').rows).toEqual([]);
  });
  it('unpaid with no day', () => {
    expect(toUnpaid({ service_date: '2026-12-01', day: null, totals: null, by_collector: [], unpaid: [] })).toMatchObject({ day: null, totals: null });
  });
  it('driver cash row: numeric strings from the database still map', () => {
    const c = toDriverCash({ session_id: S, run_no: 1, rows: [{ booking_id: B, passenger: 'Sara', seats: 1, status: 'completed', to_name: 'Gate', due: '12.50', collected: 0, balance: '12.50', due_now: true }] });
    expect(c.rows[0]).toMatchObject({ bookingId: B, status: 'completed', due: 12.5, balance: 12.5, dueNow: true });
  });
});
