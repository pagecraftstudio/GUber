import { readAgentLang } from '@/features/agents/portal/read-lang';
import { AgreementsView } from '@/components/agent/AgentViews';
import { agentPortalService } from '@/features/agents/portal/service';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import { toClientError } from '@/lib/errors';

export const metadata = { title: 'Agreements · Sales agent' };

export default async function AgreementsPage() {
  const ctx = await getAgentServiceContext();
  const agreements = await agentPortalService.agreements(ctx).catch((e) => ({ error: toClientError(e).message }));
  return <AgreementsView agreements={agreements} lang={await readAgentLang()} />;
}
