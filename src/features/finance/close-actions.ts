'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';

const input = z.discriminatedUnion('op', [
  z.strictObject({ op: z.literal('close'), month: z.string().regex(/^\d{4}-(0[1-9]|1[0-2])$/) }),
  z.strictObject({ op: z.literal('reopen'), reason: z.string().trim().min(3).max(300) }),
]);

/** Postgres derives the company from the caller and checks finance.close AND the plan; the month rules (finished month, after the current close) are enforced there. */
export async function closeAction(raw: unknown): Promise<{ ok: boolean }> {
  const p = input.safeParse(raw);
  if (!p.success) return { ok: false };
  await requireTenant(PERMISSIONS.financeClose);
  const db = await createClient();
  const i = p.data;
  const { error } = i.op === 'close' ? await db.rpc('finance_close_month', { p_month: `${i.month}-01` }) : await db.rpc('finance_reopen', { p_reason: i.reason });
  if (error) return { ok: false };
  revalidatePath('/dashboard/finance/close');
  return { ok: true };
}
