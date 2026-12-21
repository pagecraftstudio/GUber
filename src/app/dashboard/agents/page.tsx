import { AgreementsView } from '@/features/agents/company/AgreementsView';
import { loadAgreements } from '@/features/agents/company/data';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';

export const dynamic = 'force-dynamic';

export default async function AgentsPage() {
  const auth = await requireTenant(PERMISSIONS.agentsRead);
  const { agreements, routes } = await loadAgreements();
  return <AgreementsView agreements={agreements} routes={routes} canWrite={auth.membership.permissions.includes(PERMISSIONS.agentsWrite)} />;
}
