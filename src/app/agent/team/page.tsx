import { readAgentLang } from '@/features/agents/portal/read-lang';
import { TeamView } from '@/components/agent/AgentViews';
import { agentPortalService } from '@/features/agents/portal/service';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import type { RawSearchParams } from '@/features/auth/search-params';
import { toClientError } from '@/lib/errors';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Team · Sales agent' };

export default async function TeamPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getAgentServiceContext('agent.users.manage'); // others are sent back to the overview
  const notice = firstParams(await searchParams).notice ?? null;
  const [team, branches] = await Promise.all([
    agentPortalService.team(ctx).catch((e) => ({ error: toClientError(e).message })),
    agentPortalService.branches(ctx).catch(() => []),
  ]);
  return <TeamView team={team} branches={branches} notice={notice} lang={await readAgentLang()} />;
}
