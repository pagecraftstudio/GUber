'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { ROLE_SETS } from '@/features/platform/permissions';
import type { AdminActionState } from '@/features/admin/action-state';
import { mapDbError } from '@/lib/db/map-error';
import { toClientError } from '@/lib/errors';
import { getPlatformServiceContext } from '@/lib/service/server';

const topup = z.strictObject({ pair: z.string().regex(/^[0-9a-f-]{36}:[0-9a-f-]{36}$/i), amount: z.coerce.number().positive().max(10_000_000), reference: z.string().trim().min(3).max(80), key: z.string().trim().min(8).max(128) });
const decide = z.strictObject({ id: z.uuid(), approve: z.enum(['yes', 'no']), reason: z.string().trim().min(3, 'A reason is required.').max(500) });

/** Super admin only. Postgres re-checks assert_platform, the active agreement, the amount and the idempotency key. */
export async function walletTopupAction(_prev: AdminActionState, fd: FormData): Promise<AdminActionState> {
  const ctx = await getPlatformServiceContext(ROLE_SETS.superAdminOnly);
  const p = topup.safeParse({ pair: fd.get('pair'), amount: fd.get('amount'), reference: fd.get('reference'), key: fd.get('key') });
  if (!p.success) return { status: 'error', message: 'Check the amount (at most 2 decimals) and the bank reference.' };
  const [agent, company] = p.data.pair.split(':');
  const { error } = await ctx.db.rpc('admin_wallet_topup', { p_agent: agent, p_company: company, p_amount: Math.round(p.data.amount * 100) / 100, p_reference: p.data.reference, p_idempotency_key: p.data.key });
  if (error) return { status: 'error', message: toClientError(mapDbError(error)).message };
  revalidatePath('/admin/agents');
  return { status: 'ok', message: 'Top-up recorded. The money is held by the company.' };
}

/** Allowed only for approvers, and only after the company stayed silent for 10 minutes; Postgres enforces both. */
export async function platformDecideAction(_prev: AdminActionState, fd: FormData): Promise<AdminActionState> {
  const ctx = await getPlatformServiceContext();
  const p = decide.safeParse({ id: fd.get('id'), approve: fd.get('approve'), reason: fd.get('reason') });
  if (!p.success) return { status: 'error', message: p.error.issues[0]?.message ?? 'Check the form.' };
  const { error } = await ctx.db.rpc('platform_decide_agent_booking', { p_request: p.data.id, p_approve: p.data.approve === 'yes', p_reason: p.data.reason });
  if (error) return { status: 'error', message: toClientError(mapDbError(error)).message };
  revalidatePath('/admin/agents');
  return { status: 'ok', message: 'Decision recorded.' };
}

export async function setApproverAction(fd: FormData): Promise<void> {
  const ctx = await getPlatformServiceContext(ROLE_SETS.superAdminOnly);
  const p = z.strictObject({ id: z.uuid(), allowed: z.enum(['yes', 'no']) }).safeParse({ id: fd.get('id'), allowed: fd.get('allowed') });
  if (p.success) await ctx.db.rpc('admin_set_platform_approver', { p_user: p.data.id, p_allowed: p.data.allowed === 'yes' });
  revalidatePath('/admin/agents');
}

