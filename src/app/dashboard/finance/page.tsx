import { RevenueView } from '@/features/finance/RevenueView';
import { summarizeRevenue, toRevenueRows } from '@/features/finance/revenue';
import { reportRange } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';

export default async function FinancePage({ searchParams }: { searchParams: RawSearchParams }) {
  const auth = await requireTenant(PERMISSIONS.financeRead);
  const { from, to } = reportRange(firstParams(await searchParams));
  const db = await createClient();
  // The permission is held, but the plan decides whether finance exists for this company (my_finance_access checks both).
  const access = await db.rpc('my_finance_access');
  const mine = Array.isArray(access.data) ? access.data.some((a: { company_id: string }) => a.company_id === auth.membership.companyId) : false;
  if (!access.error && !mine) return <RevenueView data={[]} from={from} to={to} state="plan" />;
  const r = await db.rpc('finance_revenue', { p_from: from, p_to: to });
  try {
    if (r.error || access.error) throw new Error('load');
    const rows = toRevenueRows(r.data).filter((x) => x.companyId === auth.membership.companyId); // acting/multi-company: only the company being worked in
    return <RevenueView data={summarizeRevenue(rows)} from={from} to={to} state="ok" />;
  } catch { return <RevenueView data={[]} from={from} to={to} state="failed" />; }
}
