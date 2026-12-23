import { readAgentLang } from '@/features/agents/portal/read-lang';
import { BranchesView } from '@/components/agent/AgentViews';
import { agentPortalService } from '@/features/agents/portal/service';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import type { RawSearchParams } from '@/features/auth/search-params';
import { toClientError } from '@/lib/errors';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Branches · Sales agent' };

export default async function BranchesPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getAgentServiceContext();
  const notice = firstParams(await searchParams).notice ?? null;
  const branches = await agentPortalService.branches(ctx).catch((e) => ({ error: toClientError(e).message }));
  return <BranchesView branches={branches} canManage={ctx.permissions.has('agent.branches.manage')} notice={notice} lang={await readAgentLang()} />;
}
