import { describe, expect, it } from 'vitest';
import { groupProfit, profitView, toProfitRows } from './profit';

const r = (o: object) => ({ entity_id: 'a', label: 'A', currency: 'EGP', revenue: '100.10', expenses: '40.20', profit: '59.90', ...o });
describe('profit', () => {
  it('groups per currency, best first, unattributed last, totals reconcile', () => {
    const g = groupProfit(toProfitRows([r({ entity_id: null, label: null, revenue: 0, expenses: 5, profit: -5 }), r({ entity_id: 'b', profit: 100 }), r({}), r({ currency: 'USD' })]));
    expect(g.map((x) => x.currency)).toEqual(['EGP', 'USD']);
    expect(g[0]!.rows.map((x) => x.id)).toEqual(['b', 'a', null]);
    expect(g[0]!.revenue).toBe(200.2);
    expect(g[0]!.profit).toBe(154.9);
  });
  it('unknown view falls back to route; bad rows throw', () => {
    expect(profitView('bus')).toBe('bus'); expect(profitView('x')).toBe('route'); expect(profitView(undefined)).toBe('route');
    expect(() => toProfitRows([{ currency: 1 }])).toThrow();
  });
});
