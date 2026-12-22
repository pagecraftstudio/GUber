'use client';
import { useDsLang } from '@/ds/lang';
import type { ReportRow } from '@/features/agents/report';

const TEXT = {
  en: { from: 'From', to: 'To', show: 'Show', none: 'No sales in this period.', failed: 'The report could not be loaded. Check the dates (at most one year) and try again.', agent: 'Agent', company: 'Company', sales: 'Sales', gross: 'Gross', refunds: 'Refunds', cash: 'Cash', prepaid: 'Prepaid', commission: 'Commission', net: 'Net of refunds', total: 'Total' },
  ar: { from: 'من', to: 'إلى', show: 'عرض', none: 'مفيش مبيعات في الفترة دي.', failed: 'ماقدرناش نعرض التقرير. راجع التواريخ (سنة بحد أقصى) وجرّب تاني.', agent: 'الوكيل', company: 'الشركة', sales: 'عدد المبيعات', gross: 'الإجمالي', refunds: 'المستردات', cash: 'كاش', prepaid: 'محفظة', commission: 'العمولة', net: 'الصافي بعد الاسترداد', total: 'الإجمالي' },
} as const;
const egp = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const cell = 'px-3 py-2 text-end tabular-nums';

/** Plain GET form (no JS needed): the page reads ?from=&to= and loads the report with the viewer's own permissions. */
export function ReportView({ rows, from, to, showAgent, showCompany, failed }: { rows: ReportRow[] | null; from: string; to: string; showAgent: boolean; showCompany: boolean; failed?: boolean }) {
  const t = TEXT[useDsLang()];
  const sum = (k: keyof Pick<ReportRow, 'sales' | 'gross' | 'refunds' | 'cash' | 'prepaid' | 'commission'>) => (rows ?? []).reduce((a, r) => a + r[k], 0);
  return (
    <div className="space-y-4">
      <form method="get" className="flex flex-wrap items-end gap-3">
        <label className="text-sm text-ink-secondary">{t.from}<input type="date" name="from" defaultValue={from} dir="ltr" className="mt-1 block rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary" /></label>
        <label className="text-sm text-ink-secondary">{t.to}<input type="date" name="to" defaultValue={to} dir="ltr" className="mt-1 block rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary" /></label>
        <button type="submit" className="rounded-ds-md border border-line-default px-3 py-2 text-sm text-ink-primary">{t.show}</button>
      </form>
      {failed || !rows ? <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p> : rows.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : (
        <div className="overflow-x-auto rounded-ds-md border border-line-default bg-surface-card">
          <table className="w-full text-sm">
            <thead className="text-ink-secondary"><tr>
              {showAgent ? <th scope="col" className="px-3 py-2 text-start font-medium">{t.agent}</th> : null}
              {showCompany ? <th scope="col" className="px-3 py-2 text-start font-medium">{t.company}</th> : null}
              {([t.sales, t.gross, t.refunds, t.cash, t.prepaid, t.commission] as string[]).map((h) => <th key={h} scope="col" className="px-3 py-2 text-end font-medium">{h}</th>)}
            </tr></thead>
            <tbody>{rows.map((r) => (
              <tr key={`${r.agent}|${r.company}`} className="border-t border-line-default">
                {showAgent ? <td className="px-3 py-2"><bdi>{r.agent}</bdi></td> : null}
                {showCompany ? <td className="px-3 py-2"><bdi>{r.company}</bdi></td> : null}
                <td className={cell}>{r.sales}</td><td className={cell}>{egp(r.gross)}</td><td className={cell}>{egp(r.refunds)}</td><td className={cell}>{egp(r.cash)}</td><td className={cell}>{egp(r.prepaid)}</td><td className={cell}>{egp(r.commission)}</td>
              </tr>))}</tbody>
            <tfoot><tr className="border-t border-line-default font-medium text-ink-primary">
              <td className="px-3 py-2 text-start" colSpan={(showAgent ? 1 : 0) + (showCompany ? 1 : 0)}>{t.total} · {t.net} {egp(sum('gross') - sum('refunds'))}</td>
              <td className={cell}>{sum('sales')}</td><td className={cell}>{egp(sum('gross'))}</td><td className={cell}>{egp(sum('refunds'))}</td><td className={cell}>{egp(sum('cash'))}</td><td className={cell}>{egp(sum('prepaid'))}</td><td className={cell}>{egp(sum('commission'))}</td>
            </tr></tfoot>
          </table>
        </div>
      )}
    </div>
  );
}
