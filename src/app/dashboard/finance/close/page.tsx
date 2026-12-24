import { z } from 'zod';
import { CloseView, type CloseRow } from '@/features/finance/CloseView';
import { reportRange } from '@/features/agents/report';
import type { RawSearchParams } from '@/features/auth/search-params';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';
import { firstParams } from '@/lib/validation/common';

export const dynamic = 'force-dynamic';
type Access = { company_id: string; can_close: boolean; can_export: boolean };
const rowsSchema = z.array(z.object({ kind: z.enum(['close', 'reopen']), closed_through: z.string().nullable(), reason: z.string().nullable(), created_at: z.string(), is_current: z.boolean() }));

export default async function ClosePage({ searchParams }: { searchParams: RawSearchParams }) {
  const auth = await requireTenant(PERMISSIONS.financeRead);
  const { from, to } = reportRange(firstParams(await searchParams));
  const d = new Date();
  const maxMonth = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - 1, 1)).toISOString().slice(0, 7); // only finished months; Postgres decides by the company timezone
  const base = { rows: [], from, to, maxMonth };
  const db = await createClient();
  const access = await db.rpc('my_finance_access');
  const mine = Array.isArray(access.data) ? (access.data as Access[]).find((a) => a.company_id === auth.membership.companyId) : undefined;
  if (!access.error && !mine) return <CloseView {...base} state="plan" canClose={false} canExport={false} />;
  const s = await db.rpc('finance_close_state');
  try {
    if (s.error || access.error) throw new Error('load');
    const rows: CloseRow[] = rowsSchema.parse(s.data).map((r) => ({ kind: r.kind, closedThrough: r.closed_through, reason: r.reason, at: r.created_at, current: r.is_current }));
    return <CloseView rows={rows} from={from} to={to} maxMonth={maxMonth} state="ok" canClose={mine?.can_close ?? false} canExport={mine?.can_export ?? false} />;
  } catch { return <CloseView {...base} state="failed" canClose={false} canExport={false} />; }
}
