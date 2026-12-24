import 'server-only';
import { reportRange } from '@/features/agents/report';
import { createClient } from '@/lib/supabase/server';
import { parseExport, type ExportData } from './export';

/** Loads the three export ledgers with the caller's own session; Postgres checks finance.export and the plan and derives the company. Returns null on any failure. */
export async function loadExport(q: Record<string, string | undefined>): Promise<ExportData | null> {
  const { from, to } = reportRange(q);
  const db = await createClient();
  const [r, e, p] = await Promise.all([
    db.rpc('finance_export_revenue', { p_from: from, p_to: to }), db.rpc('finance_export_expenses', { p_from: from, p_to: to }), db.rpc('finance_export_payroll', { p_from: from, p_to: to }),
  ]);
  if (r.error || e.error || p.error) return null;
  try { return parseExport(r.data, e.data, p.data, from, to); } catch { return null; }
}
