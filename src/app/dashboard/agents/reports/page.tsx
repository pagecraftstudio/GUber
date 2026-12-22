import { AgentsTabs } from '@/features/agents/company/AgentsTabs';
import { ReportView } from '@/components/agent/ReportView';
import { reportRange, toReportRows } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';

export default async function CompanyAgentReportsPage({ searchParams }: { searchParams: RawSearchParams }) {
  await requireTenant(PERMISSIONS.agentsRead);
  const { from, to } = reportRange(firstParams(await searchParams));
  const r = await (await createClient()).rpc('company_agent_report', { p_from: from, p_to: to });
  let rows = null;
  try { rows = r.error ? null : toReportRows(r.data); } catch { rows = null; }
  return <><AgentsTabs /><ReportView rows={rows} from={from} to={to} showAgent showCompany={false} failed={!rows} /></>;
}
