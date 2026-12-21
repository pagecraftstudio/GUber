import type { PlatformServiceContext } from '@/lib/service/context';

export type AgreementAdminRow = { id: string; agentName: string; companyName: string; status: string; rate: number; min: number; max: number; modes: string[] };
type Raw = { id: string; status: string; commission_rate: number | string; min_allowed_rate: number | string; max_allowed_rate: number | string; payment_modes: string[]; agents: { name: string } | null; companies: { name: string } | null };

/** Platform staff read agreements through the platform_select policy (0130); companies and active agents feed the propose form. */
export async function loadAgreementsAdmin(ctx: PlatformServiceContext) {
  const [a, c, g] = await Promise.all([
    ctx.db.from('agent_operator_agreements').select('id,status,commission_rate,min_allowed_rate,max_allowed_rate,payment_modes,agents(name),companies(name)').order('created_at', { ascending: false }).limit(200),
    ctx.db.from('companies').select('id,name').in('status', ['trial', 'active']).is('deleted_at', null).order('name'),
    ctx.db.from('agents').select('id,name').eq('status', 'active').order('name'),
  ]);
  if (a.error || c.error || g.error) throw new Error('agreements_unavailable');
  return {
    agreements: (a.data as unknown as Raw[]).map((r): AgreementAdminRow => ({ id: r.id, agentName: r.agents?.name ?? '-', companyName: r.companies?.name ?? '-', status: r.status, rate: Number(r.commission_rate), min: Number(r.min_allowed_rate), max: Number(r.max_allowed_rate), modes: r.payment_modes })),
    companies: (c.data ?? []) as { id: string; name: string }[],
    agents: (g.data ?? []) as { id: string; name: string }[],
  };
}
