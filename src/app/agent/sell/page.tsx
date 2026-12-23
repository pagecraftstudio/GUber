import { readAgentLang } from '@/features/agents/portal/read-lang';
import { randomUUID } from 'node:crypto';
import { SellView } from '@/components/agent/SalesViews';
import { agentPortalService } from '@/features/agents/portal/service';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import type { RawSearchParams } from '@/features/auth/search-params';
import { toClientError } from '@/lib/errors';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Sell a trip · Sales agent' };
export const dynamic = 'force-dynamic';

export default async function SellPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getAgentServiceContext('agent.bookings.create');
  const notice = firstParams(await searchParams).notice ?? null;
  const [trips, branches] = await Promise.all([agentPortalService.sellableTrips(ctx).catch((e) => ({ error: toClientError(e).message })), agentPortalService.branches(ctx).catch(() => [])]);
  return <SellView trips={trips} branches={branches} notice={notice} idempotencyKey={randomUUID()} lang={await readAgentLang()} />;
}
