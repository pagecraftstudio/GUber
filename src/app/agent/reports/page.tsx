import { readAgentLang } from '@/features/agents/portal/read-lang';
import { AGENT_TEXT } from '@/features/agents/portal/text';
import { ReportView } from '@/components/agent/ReportView';
import { getAgentServiceContext } from '@/features/agents/portal/server';
import { reportRange, toReportRows } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { firstParams } from '@/lib/validation/common';

export const metadata = { title: 'Reports · Sales agent' };
export const dynamic = 'force-dynamic';

export default async function AgentReportsPage({ searchParams }: { searchParams: RawSearchParams }) {
  const ctx = await getAgentServiceContext('agent.reports.read');
  const { from, to } = reportRange(firstParams(await searchParams));
  const r = await ctx.db.rpc('agent_my_report', { p_agent: ctx.agentId, p_from: from, p_to: to });
  let rows = null;
  try { rows = r.error ? null : toReportRows(r.data); } catch { rows = null; }
  return <div className="space-y-4"><h1 className="text-2xl font-medium text-ink-primary">{AGENT_TEXT[await readAgentLang()].reports.title}</h1><ReportView rows={rows} from={from} to={to} showAgent={false} showCompany failed={!rows} /></div>;
}
