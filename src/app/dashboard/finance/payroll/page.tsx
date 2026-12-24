import { PayrollView } from '@/features/finance/PayrollView';
import { payrollMonth, toPayRules, toPayrollRun } from '@/features/finance/payroll';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';
type Access = { company_id: string; can_write: boolean; can_close: boolean };

export default async function PayrollPage({ searchParams }: { searchParams: RawSearchParams }) {
  const auth = await requireTenant(PERMISSIONS.financeRead);
  const today = new Date().toISOString().slice(0, 10);
  const month = payrollMonth(firstParams(await searchParams).month, today);
  const db = await createClient();
  const base = { run: null, rules: [], month, today };
  const access = await db.rpc('my_finance_access');
  const mine = Array.isArray(access.data) ? (access.data as Access[]).find((a) => a.company_id === auth.membership.companyId) : undefined;
  if (!access.error && !mine) return <PayrollView {...base} state="plan" canWrite={false} canClose={false} />;
  const [pr, rules] = await Promise.all([db.rpc('finance_payroll', { p_month: month }), db.rpc('finance_driver_pay')]);
  try {
    if (pr.error || rules.error || access.error) throw new Error('load');
    return <PayrollView run={toPayrollRun(pr.data)} rules={toPayRules(rules.data)} month={month} today={today} state="ok" canWrite={mine?.can_write ?? false} canClose={mine?.can_close ?? false} />;
  } catch { return <PayrollView {...base} state="failed" canWrite={false} canClose={false} />; }
}
