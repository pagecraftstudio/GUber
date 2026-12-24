'use client';
import { useDsLang } from '@/ds/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { FinanceTabs } from './FinanceTabs';
import { PROFIT_VIEWS, type CurrencyProfit, type ProfitView as View } from './profit';

const TEXT = {
  en: { title: 'Finance', text: 'Revenue received minus expenses, by trip, bus or route. Anything that cannot be tied to one is shown as Not assigned, so the totals always match.', from: 'From', to: 'To', show: 'Show',
    plan: 'Finance is not included in your plan. Ask MALAKY to enable it.', failed: 'Profit could not be loaded. Check the dates (at most one year) and try again.', none: 'Nothing recorded in this period.',
    by: 'View by', views: { trip: 'Trip', bus: 'Bus', route: 'Route' } as Record<View, string>, revenue: 'Revenue', expenses: 'Expenses', profit: 'Profit', total: 'Net profit', unassigned: 'Not assigned',
    hint: 'Link expenses to a trip, bus or route to see them here.' },
  ar: { title: 'المالية', text: 'الإيراد المستلم ناقص المصروفات، حسب الرحلة أو الأتوبيس أو الخط. أي مبلغ مش مربوط بحاجة بيظهر في «غير موزّع»، فالإجماليات دايمًا مظبوطة.', from: 'من', to: 'إلى', show: 'عرض',
    plan: 'المالية مش ضمن باقتك. كلّم مالكي يفعّلوها.', failed: 'ماقدرناش نعرض الربح. راجع التواريخ (سنة بحد أقصى) وجرّب تاني.', none: 'مفيش حاجة متسجّلة في الفترة دي.',
    by: 'عرض حسب', views: { trip: 'الرحلة', bus: 'الأتوبيس', route: 'الخط' } as Record<View, string>, revenue: 'الإيراد', expenses: 'المصروفات', profit: 'الربح', total: 'صافي الربح', unassigned: 'غير موزّع',
    hint: 'اربط المصروفات برحلة أو أتوبيس أو خط عشان تظهر هنا.' },
} as const;
const money = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const input = 'mt-1 block rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary';

export function ProfitView({ data, from, to, by, state }: { data: CurrencyProfit[]; from: string; to: string; by: View; state: 'ok' | 'failed' | 'plan' }) {
  const t = TEXT[useDsLang()];
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.text} />
      <FinanceTabs />
      {state === 'plan' ? <p role="status" className="rounded-ds-md border border-line-default bg-surface-card p-4 text-sm text-ink-secondary">{t.plan}</p> : (
        <>
          <form method="get" className="flex flex-wrap items-end gap-3">
            <label className="text-sm text-ink-secondary">{t.by}<select name="by" defaultValue={by} className={input}>{PROFIT_VIEWS.map((v) => <option key={v} value={v}>{t.views[v]}</option>)}</select></label>
            <label className="text-sm text-ink-secondary">{t.from}<input type="date" name="from" defaultValue={from} dir="ltr" className={input} /></label>
            <label className="text-sm text-ink-secondary">{t.to}<input type="date" name="to" defaultValue={to} dir="ltr" className={input} /></label>
            <button type="submit" className="rounded-ds-md border border-line-default px-3 py-2 text-sm text-ink-primary">{t.show}</button>
          </form>
          {state === 'failed' ? <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p> : data.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : data.map((c) => (
            <section key={c.currency} className="space-y-3">
              <p className="text-ink-secondary">{t.total} <span className={`ms-2 text-2xl font-medium tabular-nums ${c.profit < 0 ? 'text-status-error-fg' : 'text-ink-primary'}`} dir="ltr">{money(c.profit)} {c.currency}</span></p>
              <div className="overflow-x-auto rounded-ds-md border border-line-default bg-surface-card">
                <table className="w-full text-sm">
                  <thead className="text-ink-secondary"><tr><th scope="col" className="px-3 py-2 text-start font-medium">{t.views[by]}</th>{[t.revenue, t.expenses, t.profit].map((h) => <th key={h} scope="col" className="px-3 py-2 text-end font-medium">{h}</th>)}</tr></thead>
                  <tbody>{c.rows.map((r) => (
                    <tr key={r.id ?? 'none'} className="border-t border-line-default">
                      <td className="px-3 py-2">{r.id === null ? <span className="text-ink-secondary">{t.unassigned}</span> : <bdi>{r.label ?? r.id}</bdi>}</td>
                      <td className="px-3 py-2 text-end tabular-nums" dir="ltr">{money(r.revenue)}</td>
                      <td className="px-3 py-2 text-end tabular-nums" dir="ltr">{money(r.expenses)}</td>
                      <td className={`px-3 py-2 text-end tabular-nums ${r.profit < 0 ? 'text-status-error-fg' : ''}`} dir="ltr">{money(r.profit)}</td>
                    </tr>))}
                  </tbody>
                  <tfoot><tr className="border-t border-line-default font-medium"><td className="px-3 py-2">{c.currency}</td>{[c.revenue, c.expenses, c.profit].map((n, i) => <td key={i} className="px-3 py-2 text-end tabular-nums" dir="ltr">{money(n)}</td>)}</tr></tfoot>
                </table>
              </div>
            </section>
          ))}
          <p className="text-xs text-ink-secondary">{t.hint}</p>
        </>
      )}
    </div>
  );
}
