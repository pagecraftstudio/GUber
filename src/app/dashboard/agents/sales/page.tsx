import { SalesView } from '@/features/agents/company/SalesView';
import { loadSales } from '@/features/agents/company/sales-data';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';

export const dynamic = 'force-dynamic';

export default async function AgentSalesPage() {
  const auth = await requireTenant(PERMISSIONS.agentsRead);
  const { sales, refunds } = await loadSales();
  return <SalesView sales={sales} refunds={refunds} canWrite={auth.membership.permissions.includes(PERMISSIONS.agentsWrite)} />;
}
