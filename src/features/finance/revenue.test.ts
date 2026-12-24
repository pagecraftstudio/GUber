import { describe, expect, it } from 'vitest';
import { summarizeRevenue, toRevenueRows, type RevenueRow } from './revenue';

const r = (o: Partial<RevenueRow>): RevenueRow => ({ companyId: 'c', day: '2026-12-01', source: 'booking', routeId: 'r1', routeName: 'Cairo - Galala', currency: 'EGP', amount: 0, entries: 1, ...o });

describe('summarizeRevenue', () => {
  it('sums exactly in cents, one block per currency, never mixing them', () => {
    const out = summarizeRevenue([r({ amount: 0.1 }), r({ amount: 0.2 }), r({ currency: 'USD', amount: 5 })]);
    expect(out.map((x) => [x.currency, x.total])).toEqual([['EGP', 0.3], ['USD', 5]]);
  });
  it('groups by source, route (null = no route) and day, newest day first', () => {
    const [egp] = summarizeRevenue([
      r({ amount: 100, day: '2026-12-01' }), r({ source: 'agent_commission', amount: -10, day: '2026-12-02', routeId: null, routeName: null }),
      r({ source: 'shuttle', amount: 50, day: '2026-12-02', routeId: null, routeName: null }),
    ]);
    expect(egp!.total).toBe(140);
    expect(egp!.bySource.map((s) => [s.key, s.amount])).toEqual([['booking', 100], ['shuttle', 50], ['agent_commission', -10]]);
    expect(egp!.byRoute.map((s) => [s.label, s.amount])).toEqual([['Cairo - Galala', 100], [null, 40]]);
    expect(egp!.byDay.map((s) => [s.key, s.amount])).toEqual([['2026-12-02', 40], ['2026-12-01', 100]]);
  });
  it('parses database rows (numeric strings) and rejects bad shapes', () => {
    expect(toRevenueRows([{ company_id: 'c', day: '2026-12-01', source: 'booking', route_id: null, route_name: null, currency: 'EGP', amount: '12.50', entries: '2' }])[0]).toMatchObject({ amount: 12.5, entries: 2 });
    expect(() => toRevenueRows([{ nope: 1 }])).toThrow();
  });
  it('is empty for no rows', () => expect(summarizeRevenue([])).toEqual([]));
});
