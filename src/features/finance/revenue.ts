import { z } from 'zod';

const num = z.coerce.number();
const rawSchema = z.array(z.object({
  company_id: z.string(), day: z.string(), source: z.string(), route_id: z.string().nullable(), route_name: z.string().nullable(), currency: z.string(), amount: num, entries: num,
}));
export type RevenueRow = { companyId: string; day: string; source: string; routeId: string | null; routeName: string | null; currency: string; amount: number; entries: number };
export const toRevenueRows = (raw: unknown): RevenueRow[] =>
  rawSchema.parse(raw).map((r) => ({ companyId: r.company_id, day: r.day, source: r.source, routeId: r.route_id, routeName: r.route_name, currency: r.currency, amount: r.amount, entries: r.entries }));

export type Slice = { key: string; label: string | null; amount: number; entries: number };
export type CurrencyRevenue = { currency: string; total: number; bySource: Slice[]; byRoute: Slice[]; byDay: Slice[] };

/** Sums are done in integer cents so floats never drift. One block per currency: currencies are never mixed. */
const cents = (n: number) => Math.round(n * 100);
function add(map: Map<string, Slice & { c: number }>, key: string, label: string | null, r: RevenueRow) {
  const s = map.get(key) ?? { key, label, amount: 0, entries: 0, c: 0 };
  s.c += cents(r.amount); s.amount = s.c / 100; s.entries += r.entries; map.set(key, s);
}
const done = (m: Map<string, Slice & { c: number }>, by: (a: Slice, b: Slice) => number): Slice[] => [...m.values()].map(({ c: _c, ...s }) => s).sort(by);

/** by source: biggest first; by route: biggest first, "no route" is label null; by day: newest first. */
export function summarizeRevenue(rows: readonly RevenueRow[]): CurrencyRevenue[] {
  const out = new Map<string, { total: number; src: Map<string, Slice & { c: number }>; route: Map<string, Slice & { c: number }>; day: Map<string, Slice & { c: number }> }>();
  for (const r of rows) {
    const g = out.get(r.currency) ?? { total: 0, src: new Map(), route: new Map(), day: new Map() };
    g.total += cents(r.amount);
    add(g.src, r.source, null, r); add(g.route, r.routeId ?? '-', r.routeName, r); add(g.day, r.day, null, r);
    out.set(r.currency, g);
  }
  return [...out.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([currency, g]) => ({
    currency, total: g.total / 100,
    bySource: done(g.src, (a, b) => b.amount - a.amount), byRoute: done(g.route, (a, b) => b.amount - a.amount), byDay: done(g.day, (a, b) => (a.key < b.key ? 1 : -1)),
  }));
}
