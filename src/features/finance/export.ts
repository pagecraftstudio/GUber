import type { Cell } from 'write-excel-file/node';
import { z } from 'zod';

const num = z.coerce.number();
const revenueSchema = z.array(z.object({ day: z.string(), source: z.string(), amount: num, currency: z.string(), route_name: z.string().nullable(), reference: z.string().nullable() }));
const expenseSchema = z.array(z.object({ spent_on: z.string(), kind: z.string(), category: z.string(), account_code: z.string().nullable(), amount: num, currency: z.string(), vendor: z.string().nullable(), note: z.string().nullable(),
  bus: z.string().nullable(), route: z.string().nullable(), driver: z.string().nullable(), reason: z.string().nullable() }));
const payrollSchema = z.array(z.object({ period_month: z.string(), status: z.string(), paid_on: z.string().nullable(), driver: z.string(), salary: num, trips: num, trip_rate: num, bonus: num, advance: num, deduction: num, net: num, currency: z.string() }));

export type RevenueExportRow = z.infer<typeof revenueSchema>[number];
export type ExpenseExportRow = z.infer<typeof expenseSchema>[number];
export type PayrollExportRow = z.infer<typeof payrollSchema>[number];
export type ExportData = { from: string; to: string; revenue: RevenueExportRow[]; expenses: ExpenseExportRow[]; payroll: PayrollExportRow[] };
export const parseExport = (r: unknown, e: unknown, p: unknown, from: string, to: string): ExportData => ({ from, to, revenue: revenueSchema.parse(r), expenses: expenseSchema.parse(e), payroll: payrollSchema.parse(p) });

export type Summary = {
  currency: string; revenue: number; expenses: number; net: number; payrollNet: number;
  revenueBySource: { key: string; amount: number }[]; expensesByCategory: { key: string; accountCode: string | null; amount: number }[];
};
/** Cents everywhere, one block per currency (never mixed). Expenses are the signed ledger (reversals negative); paid payroll is already inside expenses, so payrollNet is information only. */
export function summarize(d: ExportData): Summary[] {
  const cur = new Map<string, { rs: Map<string, number>; es: Map<string, { code: string | null; c: number }>; pay: number }>();
  const g = (c: string) => { const x = cur.get(c) ?? { rs: new Map(), es: new Map(), pay: 0 }; cur.set(c, x); return x; };
  const cents = (n: number) => Math.round(n * 100);
  for (const r of d.revenue) { const x = g(r.currency); x.rs.set(r.source, (x.rs.get(r.source) ?? 0) + cents(r.amount)); }
  for (const e of d.expenses) { const x = g(e.currency); const k = x.es.get(e.category) ?? { code: e.account_code, c: 0 }; k.c += cents(e.amount); x.es.set(e.category, k); }
  for (const p of d.payroll) g(p.currency).pay += cents(p.net);
  return [...cur.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([currency, x]) => {
    const revenue = [...x.rs.values()].reduce((s, v) => s + v, 0), expenses = [...x.es.values()].reduce((s, v) => s + v.c, 0);
    return { currency, revenue: revenue / 100, expenses: expenses / 100, net: (revenue - expenses) / 100, payrollNet: x.pay / 100,
      revenueBySource: [...x.rs.entries()].map(([key, v]) => ({ key, amount: v / 100 })).sort((a, b) => b.amount - a.amount),
      expensesByCategory: [...x.es.entries()].map(([key, v]) => ({ key, accountCode: v.code, amount: v.c / 100 })).sort((a, b) => b.amount - a.amount) };
  });
}

const h = (v: string): Cell => ({ value: v, type: String, fontWeight: 'bold' });
const s = (v: string | null): Cell => ({ value: v ?? '', type: String });
const n = (v: number): Cell => ({ value: v, type: Number, format: '#,##0.00' });
const i = (v: number): Cell => ({ value: v, type: Number });

/** Stable column layout (an accountant maps these once): Summary, Revenue, Expenses, Payroll. */
export function workbookSheets(d: ExportData): { sheet: string; data: Cell[][] }[] {
  const sum: Cell[][] = [[h('Period'), s(`${d.from} to ${d.to}`)], []];
  for (const x of summarize(d)) {
    sum.push([h(x.currency)], [h('Revenue'), n(x.revenue)], [h('Expenses'), n(x.expenses)], [h('Net'), n(x.net)], [h('Payroll (included in expenses once paid)'), n(x.payrollNet)], [],
      [h('Revenue by source'), h('Amount')], ...x.revenueBySource.map((r) => [s(r.key), n(r.amount)]), [],
      [h('Expenses by category'), h('Account code'), h('Amount')], ...x.expensesByCategory.map((r) => [s(r.key), s(r.accountCode), n(r.amount)]), []);
  }
  return [
    { sheet: 'Summary', data: sum },
    { sheet: 'Revenue', data: [[h('Date'), h('Source'), h('Amount'), h('Currency'), h('Route'), h('Reference')], ...d.revenue.map((r) => [s(r.day), s(r.source), n(r.amount), s(r.currency), s(r.route_name), s(r.reference)])] },
    { sheet: 'Expenses', data: [[h('Date'), h('Type'), h('Category'), h('Account code'), h('Amount'), h('Currency'), h('Paid to'), h('Note'), h('Bus'), h('Route'), h('Driver'), h('Void reason')],
      ...d.expenses.map((e) => [s(e.spent_on), s(e.kind), s(e.category), s(e.account_code), n(e.amount), s(e.currency), s(e.vendor), s(e.note), s(e.bus), s(e.route), s(e.driver), s(e.reason)])] },
    { sheet: 'Payroll', data: [[h('Month'), h('Status'), h('Paid on'), h('Driver'), h('Salary'), h('Trips'), h('Per trip'), h('Bonus'), h('Advance'), h('Deduction'), h('Net'), h('Currency')],
      ...d.payroll.map((p) => [s(p.period_month), s(p.status), s(p.paid_on), s(p.driver), n(p.salary), i(p.trips), n(p.trip_rate), n(p.bonus), n(p.advance), n(p.deduction), n(p.net), s(p.currency)])] },
  ];
}
