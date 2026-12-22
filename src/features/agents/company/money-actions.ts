'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';

const id = z.uuid();
const reason = z.string().trim().max(500).optional();
const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const input = z.discriminatedUnion('op', [
  z.strictObject({ op: z.literal('booking'), id, approve: z.boolean(), reason }),
  z.strictObject({ op: z.literal('refund'), id, approve: z.boolean(), reason }),
  z.strictObject({ op: z.literal('create'), agreementId: id, start: day, end: day }),
  z.strictObject({ op: z.literal('close'), id }),
  z.strictObject({ op: z.literal('pay'), id, reference: z.string().trim().min(3).max(120), amount: z.number().finite() }),
  z.strictObject({ op: z.literal('cancel'), id, reason }),
]);

/** One entry point for the company's money-side answers. Postgres derives the company from the row and checks agents.write, the state and the exact amount; nothing here decides authorization. */
export async function agentMoneyAction(raw: unknown): Promise<{ ok: boolean }> {
  const p = input.safeParse(raw);
  if (!p.success) return { ok: false };
  await requireTenant(PERMISSIONS.agentsWrite);
  const db = await createClient();
  const i = p.data;
  const { error } = i.op === 'booking' ? await db.rpc('company_decide_agent_booking', { p_request: i.id, p_approve: i.approve, p_reason: i.reason || null })
    : i.op === 'refund' ? await db.rpc('company_decide_agent_refund', { p_refund: i.id, p_approve: i.approve, p_reason: i.reason || null })
    : i.op === 'create' ? await db.rpc('company_create_agent_settlement', { p_agreement: i.agreementId, p_period_start: i.start, p_period_end: i.end })
    : i.op === 'close' ? await db.rpc('company_close_agent_settlement', { p_settlement: i.id })
    : i.op === 'pay' ? await db.rpc('company_record_settlement_payment', { p_settlement: i.id, p_reference: i.reference, p_amount: i.amount })
    : await db.rpc('company_cancel_agent_settlement', { p_settlement: i.id, p_reason: i.reason || null });
  if (error) return { ok: false };
  revalidatePath('/dashboard/agents/sales');
  revalidatePath('/dashboard/agents/money');
  return { ok: true };
}
