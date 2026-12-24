import { ProfitView } from '@/features/finance/ProfitView';
import { groupProfit, profitView, toProfitRows } from '@/features/finance/profit';
import { reportRange } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';

export default async function ProfitPage({ searchParams }: { searchParams: RawSearchParams }) {
  const auth = await requireTenant(PERMISSIONS.financeRead);
  const q = firstParams(await searchParams);
  const { from, to } = reportRange(q);
  const by = profitView(q.by);
  const db = await createClient();
  const access = await db.rpc('my_finance_access');
  const mine = Array.isArray(access.data) ? access.data.some((a: { company_id: string }) => a.company_id === auth.membership.companyId) : false;
  if (!access.error && !mine) return <ProfitView data={[]} from={from} to={to} by={by} state="plan" />;
  const r = await db.rpc('finance_profit', { p_from: from, p_to: to, p_by: by });
  try {
    if (r.error || access.error) throw new Error('load');
    return <ProfitView data={groupProfit(toProfitRows(r.data))} from={from} to={to} by={by} state="ok" />;
  } catch { return <ProfitView data={[]} from={from} to={to} by={by} state="failed" />; }
}
