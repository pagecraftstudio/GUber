import { ExpensesView, type ExpensesProps, type Option } from '@/features/finance/ExpensesView';
import { toExpenseRows } from '@/features/finance/expenses';
import { reportRange } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';
type Row = { id: string; name?: string; plate_number?: string; full_name?: string; is_active?: boolean; account_code?: string | null };
const opts = (d: Row[] | null, f: (r: Row) => string): Option[] => (d ?? []).map((r) => ({ id: r.id, label: f(r) }));

export default async function ExpensesPage({ searchParams }: { searchParams: RawSearchParams }) {
  const auth = await requireTenant(PERMISSIONS.financeRead);
  const { from, to } = reportRange(firstParams(await searchParams));
  const db = await createClient();
  const base = { from, to, today: new Date().toISOString().slice(0, 10), categories: [], buses: [], routes: [], drivers: [], rows: [] } satisfies Omit<ExpensesProps, 'state' | 'canWrite'>;
  const access = await db.rpc('my_finance_access');
  const mine = Array.isArray(access.data) ? (access.data as { company_id: string; can_write: boolean }[]).find((a) => a.company_id === auth.membership.companyId) : undefined;
  if (!access.error && !mine) return <ExpensesView {...base} state="plan" canWrite={false} />;
  const co = auth.membership.companyId;
  const [ex, cat, bus, route, drv] = await Promise.all([
    db.rpc('finance_expenses', { p_from: from, p_to: to }),
    db.from('expense_categories').select('id,name,is_active,account_code').eq('company_id', co).order('name'),
    db.from('buses').select('id,plate_number').eq('company_id', co).order('plate_number'),
    db.from('routes').select('id,name').eq('company_id', co).order('name'),
    db.from('drivers').select('id,full_name').eq('company_id', co).order('full_name'),
  ]);
  try {
    if (ex.error || access.error || cat.error) throw new Error('load');
    const rows = toExpenseRows(ex.data);
    // Receipts are private: a short-lived signed link is made with the viewer's own session (Storage policy needs finance.read).
    for (const r of rows) for (const x of r.receipts) x.url = (await db.storage.from('expense-receipts').createSignedUrl(x.path, 300)).data?.signedUrl;
    const categories = ((cat.data ?? []) as Row[]).map((c) => ({ id: c.id, label: c.name ?? '', active: c.is_active !== false, accountCode: c.account_code ?? null }));
    return <ExpensesView {...base} rows={rows} categories={categories} buses={opts(bus.data, (r) => r.plate_number ?? '')} routes={opts(route.data, (r) => r.name ?? '')} drivers={opts(drv.data, (r) => r.full_name ?? '')} state="ok" canWrite={mine?.can_write ?? false} />;
  } catch { return <ExpensesView {...base} state="failed" canWrite={false} />; }
}
