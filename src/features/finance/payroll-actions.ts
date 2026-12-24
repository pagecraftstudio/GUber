'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';

const id = z.uuid();
const money = z.coerce.number().min(0).max(9_999_999_999.99);
const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const input = z.discriminatedUnion('op', [
  z.strictObject({ op: z.literal('rule'), driver: id, salary: money, rate: money, from: day }),
  z.strictObject({ op: z.literal('create'), month: day }),
  z.strictObject({ op: z.literal('refresh'), run: id }),
  z.strictObject({ op: z.literal('line'), line: id, bonus: money, advance: money, deduction: money, note: z.string().trim().max(300).optional() }),
  z.strictObject({ op: z.literal('approve'), run: id }),
  z.strictObject({ op: z.literal('pay'), run: id, paidOn: day }),
]);

/** Postgres derives the company from the caller and checks finance.write (edits) or finance.close (approve, pay) AND the plan. Nothing here authorizes. */
export async function payrollAction(raw: unknown): Promise<{ ok: boolean }> {
  const p = input.safeParse(raw);
  if (!p.success) return { ok: false };
  const i = p.data;
  await requireTenant(i.op === 'approve' || i.op === 'pay' ? PERMISSIONS.financeClose : PERMISSIONS.financeWrite);
  const db = await createClient();
  const { error } = i.op === 'rule' ? await db.rpc('finance_set_driver_pay', { p_driver: i.driver, p_salary: i.salary, p_rate: i.rate, p_from: i.from })
    : i.op === 'create' ? await db.rpc('finance_payroll_create', { p_month: i.month })
    : i.op === 'refresh' ? await db.rpc('finance_payroll_refresh', { p_run: i.run })
    : i.op === 'line' ? await db.rpc('finance_payroll_set_line', { p_line: i.line, p_bonus: i.bonus, p_advance: i.advance, p_deduction: i.deduction, p_note: i.note || null })
    : i.op === 'approve' ? await db.rpc('finance_payroll_approve', { p_run: i.run })
    : await db.rpc('finance_payroll_pay', { p_run: i.run, p_paid_on: i.paidOn });
  if (error) return { ok: false };
  revalidatePath('/dashboard/finance/payroll');
  revalidatePath('/dashboard/finance/expenses');
  return { ok: true };
}
