import { readAgentLang } from '@/features/agents/portal/read-lang';
import { OverviewView } from '@/components/agent/AgentViews';
import { getAgentServiceContext } from '@/features/agents/portal/server';

export default async function AgentHome() {
  const ctx = await getAgentServiceContext();
  return <OverviewView agentName={ctx.agentName} role={ctx.role} permissions={ctx.permissions} lang={await readAgentLang()} />;
}
