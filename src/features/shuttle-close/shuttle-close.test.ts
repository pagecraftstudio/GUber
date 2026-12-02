import { describe, expect, it, vi } from 'vitest';
import { tenantCtx } from '@/test/helpers';
import type { ShuttleCloseRepository } from './repository';
import { reconcileSchema } from './schema';
import { makeShuttleCloseService } from './service';
import { toCloseAnswer, toDayLedger, toReconcileAnswer } from './types';

const D = '00000000-0000-4000-8000-000000009401';
const C = '00000000-0000-4000-8000-000000009402';
const repo = (): ShuttleCloseRepository => ({
  ledger: vi.fn(async () => toDayLedger({})), close: vi.fn(async () => toCloseAnswer({})), reconcile: vi.fn(async () => toReconcileAnswer({})), attention: vi.fn(async () => ({ halted: 0, overdueLegs: 0, requestsWaiting: 0 })),
});

describe('permission matrix', () => {
  it('close needs shuttle.operate, reconcile needs shuttle.config, ledger needs shuttle.read', async () => {
    const r = repo(); const s = makeShuttleCloseService(r);
    await expect(s.close(tenantCtx(['shuttle.read']), D)).rejects.toMatchObject({ code: 'forbidden' });
    await s.close(tenantCtx(['shuttle.operate']), D);
    await expect(s.reconcile(tenantCtx(['shuttle.operate', 'shuttle.cash']), { dayId: D, declared: [] })).rejects.toMatchObject({ code: 'forbidden' });
    await s.reconcile(tenantCtx(['shuttle.config']), { dayId: D, declared: [] });
    await expect(s.ledger(tenantCtx(['shuttle.cash']), D)).rejects.toMatchObject({ code: 'forbidden' });
    await s.ledger(tenantCtx(['shuttle.read']), D);
    await s.attention(tenantCtx(['shuttle.read']), D);
    await expect(s.attention(tenantCtx(['shuttle.cash']), D)).rejects.toMatchObject({ code: 'forbidden' });
    expect([r.close, r.reconcile, r.ledger].map((f) => (f as ReturnType<typeof vi.fn>).mock.calls.length)).toEqual([1, 1, 1]);
  });
  it('validates after authorizing, and never reaches the database on bad input', async () => {
    const r = repo(); const s = makeShuttleCloseService(r);
    await expect(s.close(tenantCtx(['shuttle.operate']), 'nope')).rejects.toMatchObject({ code: 'validation' });
    expect(r.close).not.toHaveBeenCalled();
  });
});

describe('reconcileSchema', () => {
  const ok = { dayId: D, declared: [{ collectorId: C, method: 'cash', amount: 10.5 }] };
  it('accepts a normal declaration and a null collector', () => {
    expect(reconcileSchema.safeParse(ok).success).toBe(true);
    expect(reconcileSchema.safeParse({ ...ok, declared: [{ collectorId: null, method: 'instapay', amount: 0 }] }).success).toBe(true);
  });
  it.each([
    ['negative', { collectorId: C, method: 'cash', amount: -1 }],
    ['three decimals', { collectorId: C, method: 'cash', amount: 1.005 }],
    ['unknown method', { collectorId: C, method: 'card', amount: 1 }],
    ['too big', { collectorId: C, method: 'cash', amount: 10_000_001 }],
  ])('rejects %s', (_n, line) => expect(reconcileSchema.safeParse({ ...ok, declared: [line] }).success).toBe(false));
  it('rejects a duplicate (collector, method) and a short note, and an extra company id', () => {
    const l = { collectorId: C, method: 'cash' as const, amount: 1 };
    expect(reconcileSchema.safeParse({ ...ok, declared: [l, l] }).success).toBe(false);
    expect(reconcileSchema.safeParse({ ...ok, note: 'x' }).success).toBe(false);
    expect(reconcileSchema.safeParse({ ...ok, companyId: C }).success).toBe(false);
  });
});

describe('mappers', () => {
  it('unknown outcomes become unknown and nothing crashes on empty input', () => {
    expect(toCloseAnswer({ outcome: 'zzz' }).outcome).toBe('unknown');
    expect(toReconcileAnswer({ outcome: 'zzz' }).outcome).toBe('unknown');
    expect(toDayLedger(null).cash).toBeNull();
  });
  it('maps blockers, the cash part and a stored reconciliation', () => {
    const l = toDayLedger({ day: { id: D, status: 'closed', service_date: '2026-12-02' }, blockers: { sessions_live: 1, legs_in_transit: 2, aboard: '3', live_sessions: [{ session_id: C, plate: 'A1', state: 'live' }] },
      cash: { totals: { due: '10.00', collected: 8, outstanding: 2, pass_bookings: 1, unpaid_bookings: 1 }, expected: [{ collector_id: C, name: 'Sam', method: 'cash', expected: 8 }], reconciliation: { reconciliation_id: D, lines: [{ method: 'instapay', expected: 1, declared: 0, difference: -1 }], note: 'short' } } });
    expect(l.blockers).toMatchObject({ sessionsLive: 1, legsInTransit: 2, aboard: 3 });
    expect(l.cash?.totals.due).toBe(10);
    expect(l.cash?.reconciliation?.lines[0]).toMatchObject({ method: 'instapay', difference: -1 });
  });
});
