import { MoneyView } from '@/features/agents/company/MoneyView';
import { loadAgreements } from '@/features/agents/company/data';
import { loadMoney } from '@/features/agents/company/sales-data';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';

export const dynamic = 'force-dynamic';

export default async function AgentMoneyPage() {
  const auth = await requireTenant(PERMISSIONS.agentsRead);
  const [{ wallets, settlements }, { agreements }] = await Promise.all([loadMoney(), loadAgreements()]);
  const active = agreements.filter((a) => a.status === 'active').map((a) => ({ id: a.id, name: a.agentName }));
  return <MoneyView wallets={wallets} settlements={settlements} agreements={active} canWrite={auth.membership.permissions.includes(PERMISSIONS.agentsWrite)} />;
}
