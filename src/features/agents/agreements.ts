'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { ROLE_SETS } from '@/features/platform/permissions';
import { mapDbError } from '@/lib/db/map-error';
import { toClientError } from '@/lib/errors';
import { getPlatformServiceContext } from '@/lib/service/server';
import type { AdminActionState } from '@/features/admin/action-state';

const rate = z.coerce.number().min(0).max(100).transform((p) => p / 100); // typed as percent, stored as a fraction
const propose = z.strictObject({
  agentId: z.uuid(), companyId: z.uuid(), base: rate, min: rate, max: rate,
  modes: z.array(z.enum(['cash', 'prepaid'])).min(1), cycle: z.enum(['weekly', 'biweekly', 'monthly']),
}).refine((v) => v.min <= v.base && v.base <= v.max, { message: 'Base rate must sit between the minimum and the maximum.', path: ['base'] });

/** Super admin only: the service context is checked here and again by assert_platform in Postgres. */
export async function proposeAgreementAction(_prev: AdminActionState, fd: FormData): Promise<AdminActionState> {
  const ctx = await getPlatformServiceContext(ROLE_SETS.superAdminOnly);
  const p = propose.safeParse({ agentId: fd.get('agentId'), companyId: fd.get('companyId'), base: fd.get('base'), min: fd.get('min'), max: fd.get('max'), modes: fd.getAll('modes'), cycle: fd.get('cycle') });
  if (!p.success) return { status: 'error', message: p.error.issues[0]?.message ?? 'Check the form and try again.' };
  const v = p.data;
  const { error } = await ctx.db.rpc('admin_propose_agreement', { p_agent: v.agentId, p_company: v.companyId, p_base: v.base, p_min: v.min, p_max: v.max, p_modes: v.modes, p_cycle: v.cycle });
  if (error) return { status: 'error', message: toClientError(mapDbError(error)).message };
  revalidatePath('/admin/agents');
  return { status: 'ok', message: 'Proposal sent. The company must accept it.' };
}

export async function setAgreementStatusAction(fd: FormData): Promise<void> {
  const ctx = await getPlatformServiceContext(ROLE_SETS.superAdminOnly);
  const p = z.strictObject({ id: z.uuid(), status: z.enum(['active', 'suspended', 'terminated']) }).safeParse({ id: fd.get('id'), status: fd.get('status') });
  if (p.success) await ctx.db.rpc('admin_set_agreement_status', { p_agreement: p.data.id, p_status: p.data.status });
  revalidatePath('/admin/agents');
}
