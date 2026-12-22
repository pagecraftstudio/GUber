import { ReportView } from '@/components/agent/ReportView';
import { reportRange, toReportRows } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { getPlatformServiceContext } from '@/lib/service/server';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Agent reports · Admin' };
export const dynamic = 'force-dynamic';

export default async function PlatformAgentReportsPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getPlatformServiceContext();
  const { from, to } = reportRange(firstParams(await searchParams));
  const r = await ctx.db.rpc('platform_agent_report', { p_from: from, p_to: to });
  let rows = null;
  try { rows = r.error ? null : toReportRows(r.data); } catch { rows = null; }
  return <div className="space-y-4"><h1 className="text-2xl font-medium text-ink-primary">Agent reports</h1><ReportView rows={rows} from={from} to={to} showAgent showCompany failed={!rows} /></div>;
}
