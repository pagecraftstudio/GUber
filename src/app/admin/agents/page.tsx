import { AgreementsAdmin } from '@/components/admin/masar/AgreementsAdmin';
import { loadAgreementsAdmin } from '@/features/agents/agreements-data';
import Link from 'next/link';
import { randomUUID } from 'node:crypto';
import { AgentsPlatformMoney } from '@/components/admin/masar/AgentsPlatformMoney';
import { loadPlatformMoney } from '@/features/agents/platform-money-data';
import { AgentsAdminView } from '@/components/admin/masar/AgentsAdminView';
import { agentService } from '@/features/agents/service';
import type { AgentRow } from '@/features/agents/schema';
import type { RawSearchParams } from '@/features/auth/search-params';
import { toClientError } from '@/lib/errors';
import { getPlatformServiceContext } from '@/lib/service/server';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Agents · Admin' };
export const dynamic = 'force-dynamic';

/** Every platform role may read the agents; only super_admin sees the controls (the service and Postgres refuse everyone else regardless). */
export default async function AgentsPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getPlatformServiceContext();
  const n = firstParams(await searchParams).notice;
  let result: { data: AgentRow[] } | { error: string };
  try {
    result = { data: await agentService.list(ctx) };
  } catch (e) {
    result = { error: toClientError(e).message };
  }
  const isSuper = ctx.auth.platformRole === 'super_admin';
  const ag = await loadAgreementsAdmin(ctx).catch(() => null);
  const money = await loadPlatformMoney(ctx, isSuper).catch(() => null);
  return (
    <div className="space-y-10">
      <Link href="/admin/agents/reports" className="text-sm text-ink-primary underline">Agent reports</Link>
      <AgentsAdminView result={result} isSuper={isSuper} notice={n === 'saved' || n === 'error' ? n : null} />
      {ag ? <AgreementsAdmin {...ag} isSuper={isSuper} /> : null}
      {money ? <AgentsPlatformMoney {...money} topupKey={randomUUID()} isSuper={isSuper} /> : null}
    </div>
  );
}
