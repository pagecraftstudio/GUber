import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';

const row = z.object({
  id: z.string(), agent_name: z.string(), agent_phone: z.string().nullable(), status: z.string(),
  base_rate: z.coerce.number(), min_rate: z.coerce.number(), max_rate: z.coerce.number(), commission_rate: z.coerce.number(),
  payment_modes: z.array(z.string()), settlement_cycle: z.string(), route_ids: z.array(z.string()), created_at: z.string(),
});
export type AgreementRow = { id: string; agentName: string; agentPhone: string | null; status: string; base: number; min: number; max: number; rate: number; modes: string[]; cycle: string; routeIds: string[]; createdAt: string };
export type RouteOption = { id: string; name: string };

/** Agreements of the signed-in company (the function derives the company from the session and checks agents.read) plus the company's own routes for the picker. */
export async function loadAgreements(): Promise<{ agreements: AgreementRow[]; routes: RouteOption[] }> {
  await requireTenant(PERMISSIONS.agentsRead);
  const db = await createClient();
  const [a, r] = await Promise.all([db.rpc('company_agent_agreements'), db.from('routes').select('id,name').is('deleted_at', null).order('name')]);
  if (a.error || r.error) throw new Error('agreements_unavailable');
  const rows = z.array(row).parse(a.data);
  return {
    agreements: rows.map((x) => ({ id: x.id, agentName: x.agent_name, agentPhone: x.agent_phone, status: x.status, base: x.base_rate, min: x.min_rate, max: x.max_rate, rate: x.commission_rate, modes: x.payment_modes, cycle: x.settlement_cycle, routeIds: x.route_ids, createdAt: x.created_at })),
    routes: (r.data ?? []).map((x) => ({ id: x.id as string, name: x.name as string })),
  };
}
