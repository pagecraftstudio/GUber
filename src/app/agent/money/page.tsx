import { readAgentLang } from '@/features/agents/portal/read-lang';
import { MoneyView } from '@/components/agent/SalesViews';
import { agentPortalService } from '@/features/agents/portal/service';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import { toClientError } from '@/lib/errors';

export const metadata = { title: 'Money · Sales agent' };

export default async function MoneyPage() {
  const ctx = await getAgentServiceContext();
  const err = (e: unknown) => ({ error: toClientError(e).message });
  const wallets = ctx.permissions.has('agent.wallet.read') ? await agentPortalService.wallets(ctx).catch(err) : null;
  const settlements = ctx.permissions.has('agent.settlements.read') ? await agentPortalService.settlements(ctx).catch(err) : null;
  return <MoneyView wallets={wallets} settlements={settlements} lang={await readAgentLang()} />;
}
