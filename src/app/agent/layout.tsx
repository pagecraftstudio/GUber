import type { Metadata } from 'next';
import { AgentShell } from '@/components/agent/AgentShell';
import { logoutAction } from '@/features/auth/actions';
import { readAgentLang } from '@/features/agents/portal/read-lang';
import { getAgentServiceContext } from '@/features/agents/portal/server';

export const metadata: Metadata = { title: 'Sales agent', robots: { index: false, follow: false } };
export const dynamic = 'force-dynamic';

export default async function AgentLayout({ children }: { children: React.ReactNode }) {
  const ctx = await getAgentServiceContext(); // the gate: re-verified on every request, 404 for anyone who is not an active agent member
  const lang = await readAgentLang();
  return <AgentShell lang={lang} agentName={ctx.agentName} role={ctx.role} permissions={ctx.permissions} logoutAction={logoutAction}>{children}</AgentShell>;
}
