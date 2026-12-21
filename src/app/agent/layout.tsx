import type { Metadata } from 'next';
import { AgentShell } from '@/components/agent/AgentShell';
import { logoutAction } from '@/features/auth/actions';
import { getAgentServiceContext } from '@/features/agents/portal/server';

export const metadata: Metadata = { title: 'Sales agent', robots: { index: false, follow: false } };
export const dynamic = 'force-dynamic';

export default async function AgentLayout({ children }: { children: React.ReactNode }) {
  const ctx = await getAgentServiceContext(); // the gate: re-verified on every request, 404 for anyone who is not an active agent member
  return <AgentShell agentName={ctx.agentName} role={ctx.role} permissions={ctx.permissions} logoutAction={logoutAction}>{children}</AgentShell>;
}
