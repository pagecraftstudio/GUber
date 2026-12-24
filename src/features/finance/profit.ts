import { z } from 'zod';

export const PROFIT_VIEWS = ['trip', 'bus', 'route'] as const;
export type ProfitView = (typeof PROFIT_VIEWS)[number];
export const profitView = (v: string | undefined): ProfitView => (PROFIT_VIEWS as readonly string[]).includes(v ?? '') ? (v as ProfitView) : 'route';

const num = z.coerce.number();
const rawSchema = z.array(z.object({ entity_id: z.string().nullable(), label: z.string().nullable(), currency: z.string(), revenue: num, expenses: num, profit: num }));
export type ProfitRow = { id: string | null; label: string | null; currency: string; revenue: number; expenses: number; profit: number };
export type CurrencyProfit = { currency: string; revenue: number; expenses: number; profit: number; rows: ProfitRow[] };

export const toProfitRows = (raw: unknown): ProfitRow[] => rawSchema.parse(raw).map((r) => ({ id: r.entity_id, label: r.label, currency: r.currency, revenue: r.revenue, expenses: r.expenses, profit: r.profit }));

/** One block per currency (never mixed). Rows: best profit first, the unattributed row (id null) always last. Totals are summed in cents. */
export function groupProfit(rows: readonly ProfitRow[]): CurrencyProfit[] {
  const m = new Map<string, ProfitRow[]>();
  for (const r of rows) m.set(r.currency, [...(m.get(r.currency) ?? []), r]);
  const c = (n: number) => Math.round(n * 100);
  return [...m.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([currency, rs]) => ({
    currency, rows: [...rs].sort((a, b) => (a.id === null ? 1 : b.id === null ? -1 : b.profit - a.profit)),
    revenue: rs.reduce((s, r) => s + c(r.revenue), 0) / 100, expenses: rs.reduce((s, r) => s + c(r.expenses), 0) / 100, profit: rs.reduce((s, r) => s + c(r.profit), 0) / 100,
  }));
}
