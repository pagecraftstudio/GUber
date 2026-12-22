import { z } from 'zod';

const num = z.coerce.number();
export const reportRawSchema = z.array(z.object({
  agent_id: z.string(), agent_name: z.string(), company_id: z.string(), company_name: z.string(), sales_count: num, gross_sales: num, refunds_total: num, cash_sales: num, prepaid_sales: num, commission_total: num,
}));
export type ReportRow = { agent: string; company: string; sales: number; gross: number; refunds: number; cash: number; prepaid: number; commission: number };
export const toReportRows = (raw: unknown): ReportRow[] => reportRawSchema.parse(raw).map((x) => ({ agent: x.agent_name, company: x.company_name, sales: x.sales_count, gross: x.gross_sales, refunds: x.refunds_total, cash: x.cash_sales, prepaid: x.prepaid_sales, commission: x.commission_total }));

const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const cairoToday = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Africa/Cairo' });
/** ?from=&to= (yyyy-mm-dd). Anything invalid falls back to the last 30 days; the database refuses ranges over a year. */
export function reportRange(sp: Record<string, string | undefined>): { from: string; to: string } {
  const to = day.safeParse(sp.to).success ? (sp.to as string) : cairoToday();
  const from = day.safeParse(sp.from).success ? (sp.from as string) : new Date(new Date(`${to}T00:00:00Z`).getTime() - 29 * 86400000).toISOString().slice(0, 10);
  return { from, to };
}
