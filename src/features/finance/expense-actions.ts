'use server';
import { randomUUID } from 'node:crypto';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { MAX_RECEIPT_BYTES, sniffReceipt } from './expenses';

const id = z.uuid();
const optId = z.preprocess((v) => (v === '' ? undefined : v), id.optional());
const input = z.discriminatedUnion('op', [
  z.strictObject({ op: z.literal('add'), category: id, amount: z.coerce.number().positive().max(9_999_999_999.99), spentOn: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
    vendor: z.string().trim().max(120).optional(), note: z.string().trim().max(500).optional(), bus: optId, route: optId, driver: optId }),
  z.strictObject({ op: z.literal('void'), id, reason: z.string().trim().min(3).max(300) }),
  z.strictObject({ op: z.literal('category'), id: optId, name: z.string().trim().min(1).max(80), accountCode: z.string().trim().max(40).optional(), active: z.boolean() }),
]);
export type FinanceResult = { ok: boolean };

/** Postgres derives the company from the caller and checks finance.write AND the plan; nothing here authorizes. */
export async function expenseAction(raw: unknown): Promise<FinanceResult> {
  const p = input.safeParse(raw);
  if (!p.success) return { ok: false };
  await requireTenant(PERMISSIONS.financeWrite);
  const db = await createClient();
  const i = p.data;
  const { error } = i.op === 'add'
    ? await db.rpc('finance_add_expense', { p_category: i.category, p_amount: i.amount, p_spent_on: i.spentOn, p_vendor: i.vendor || null, p_note: i.note || null, p_bus: i.bus ?? null, p_trip: null, p_route: i.route ?? null, p_driver: i.driver ?? null })
    : i.op === 'void' ? await db.rpc('finance_void_expense', { p_expense: i.id, p_reason: i.reason })
    : await db.rpc('finance_save_category', { p_id: i.id ?? null, p_name: i.name, p_account_code: i.accountCode || null, p_active: i.active });
  if (error) return { ok: false };
  revalidatePath('/dashboard/finance/expenses');
  return { ok: true };
}

/** The file is sniffed on the server, uploaded under <company>/<expense>/<uuid>.<ext> with the user's own session (Storage policy re-checks company, expense, permission and plan), then registered by RPC. */
export async function uploadReceiptAction(form: FormData): Promise<FinanceResult> {
  const expense = id.safeParse(form.get('expense'));
  const file = form.get('file');
  if (!expense.success || !(file instanceof File) || file.size === 0 || file.size > MAX_RECEIPT_BYTES) return { ok: false };
  const auth = await requireTenant(PERMISSIONS.financeWrite);
  const bytes = new Uint8Array(await file.arrayBuffer());
  const type = sniffReceipt(bytes);
  if (!type) return { ok: false };
  const db = await createClient();
  const path = `${auth.membership.companyId}/${expense.data}/${randomUUID()}.${type.ext}`;
  const up = await db.storage.from('expense-receipts').upload(path, bytes, { contentType: type.mime, upsert: false });
  if (up.error) return { ok: false };
  const { error } = await db.rpc('finance_register_receipt', { p_expense: expense.data, p_path: path });
  if (error) return { ok: false };
  revalidatePath('/dashboard/finance/expenses');
  return { ok: true };
}
