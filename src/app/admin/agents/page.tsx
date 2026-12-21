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
  return <AgentsAdminView result={result} isSuper={ctx.auth.platformRole === 'super_admin'} notice={n === 'saved' || n === 'error' ? n : null} />;
}
