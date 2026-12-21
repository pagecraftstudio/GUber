'use server';
import { revalidatePath } from 'next/cache';
import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';

const id = z.uuid();
const input = z.discriminatedUnion('op', [
  z.strictObject({ op: z.literal('respond'), id, accept: z.boolean(), rate: z.number().min(0).max(1).optional() }),
  z.strictObject({ op: z.literal('rate'), id, rate: z.number().min(0).max(1) }),
  z.strictObject({ op: z.literal('status'), id, status: z.enum(['active', 'suspended', 'terminated']) }),
  z.strictObject({ op: z.literal('routes'), id, routeIds: z.array(id).max(200) }),
]);

/** One entry point for the four company-side answers. Postgres derives the company from the agreement and checks agents.write, the rate bounds and the suspension side; nothing here decides authorization. */
export async function agreementAction(raw: unknown): Promise<{ ok: boolean }> {
  const p = input.safeParse(raw);
  if (!p.success) return { ok: false };
  await requireTenant(PERMISSIONS.agentsWrite);
  const db = await createClient();
  const i = p.data;
  const { error } = i.op === 'respond' ? await db.rpc('company_respond_agreement', { p_agreement: i.id, p_accept: i.accept, p_rate: i.rate ?? null })
    : i.op === 'rate' ? await db.rpc('company_set_agreement_rate', { p_agreement: i.id, p_rate: i.rate })
    : i.op === 'status' ? await db.rpc('company_set_agreement_status', { p_agreement: i.id, p_status: i.status })
    : await db.rpc('company_set_agreement_routes', { p_agreement: i.id, p_route_ids: i.routeIds });
  if (error) return { ok: false };
  revalidatePath('/dashboard/agents');
  return { ok: true };
}
