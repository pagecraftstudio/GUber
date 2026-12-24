import { z } from 'zod';

const num = z.coerce.number();
const lineSchema = z.array(z.object({
  run_id: z.string(), status: z.enum(['draft', 'approved', 'paid']), period_month: z.string(), currency: z.string(), paid_on: z.string().nullable(), line_id: z.string(), driver_id: z.string(), driver_name: z.string(),
  salary: num, trips_count: num, trip_rate: num, bonus: num, advance: num, deduction: num, shuttle_difference: num, note: z.string().nullable(), net: num,
}));
const paySchema = z.array(z.object({ driver_id: z.string(), driver_name: z.string(), driver_status: z.string(), monthly_salary: num.nullable(), per_trip_rate: num.nullable(), effective_from: z.string().nullable() }));

export type PayrollLine = { id: string; driverId: string; driverName: string; salary: number; trips: number; rate: number; bonus: number; advance: number; deduction: number; shuttleDifference: number; note: string | null; net: number };
export type PayrollRun = { id: string; status: 'draft' | 'approved' | 'paid'; month: string; currency: string; paidOn: string | null; lines: PayrollLine[]; total: number };
export type PayRule = { driverId: string; driverName: string; active: boolean; salary: number | null; rate: number | null; from: string | null };

export function toPayrollRun(raw: unknown): PayrollRun | null {
  const rows = lineSchema.parse(raw);
  const f = rows[0];
  if (!f) return null;
  const lines = rows.map((r) => ({ id: r.line_id, driverId: r.driver_id, driverName: r.driver_name, salary: r.salary, trips: r.trips_count, rate: r.trip_rate, bonus: r.bonus, advance: r.advance, deduction: r.deduction, shuttleDifference: r.shuttle_difference, note: r.note, net: r.net }));
  return { id: f.run_id, status: f.status, month: f.period_month, currency: f.currency, paidOn: f.paid_on, lines, total: lines.reduce((s, l) => s + Math.round(l.net * 100), 0) / 100 };
}
export const toPayRules = (raw: unknown): PayRule[] => paySchema.parse(raw).map((r) => ({ driverId: r.driver_id, driverName: r.driver_name, active: r.driver_status === 'active', salary: r.monthly_salary, rate: r.per_trip_rate, from: r.effective_from }));

/** ?month=YYYY-MM, anything else means the current month. Returns the first day of the month. */
export function payrollMonth(q: string | undefined, today: string): string {
  return q && /^\d{4}-(0[1-9]|1[0-2])$/.test(q) ? `${q}-01` : `${today.slice(0, 7)}-01`;
}
