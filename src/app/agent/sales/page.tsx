import { readAgentLang } from '@/features/agents/portal/read-lang';
import { SalesView } from '@/components/agent/SalesViews';
import { agentPortalService } from '@/features/agents/portal/service';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import type { RawSearchParams } from '@/features/auth/search-params';
import { toClientError } from '@/lib/errors';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Sales · Sales agent' };

export default async function SalesPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getAgentServiceContext('agent.bookings.read');
  const notice = firstParams(await searchParams).notice ?? null;
  const [sales, refunds] = await Promise.all([agentPortalService.sales(ctx).catch((e) => ({ error: toClientError(e).message })), agentPortalService.refunds(ctx).catch(() => [])]);
  return <SalesView sales={sales} refunds={refunds} canCancel={ctx.permissions.has('agent.bookings.cancel')} canCollect={ctx.permissions.has('agent.collections.create')} notice={notice} lang={await readAgentLang()} />;
}
