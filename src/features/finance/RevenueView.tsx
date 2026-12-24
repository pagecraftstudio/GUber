'use client';
import { useDsLang } from '@/ds/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { FinanceTabs } from './FinanceTabs';
import type { CurrencyRevenue, Slice } from './revenue';

const TEXT = {
  en: { title: 'Finance', text: 'Revenue by the day money was received. Refunds and agent commission are subtracted.', from: 'From', to: 'To', show: 'Show',
    none: 'No money recorded in this period.', failed: 'Revenue could not be loaded. Check the dates (at most one year) and try again.', plan: 'Finance is not included in your plan. Ask MALAKY to enable it.',
    total: 'Net revenue', bySource: 'By source', byRoute: 'By route', byDay: 'By day', source: 'Source', route: 'Route', day: 'Day', amount: 'Amount', entries: 'Entries', noRoute: 'No route',
    src: { booking: 'Bookings', subscription: 'Subscriptions', shuttle: 'Shuttle', agent: 'Agent sales', agent_refund: 'Agent refunds', agent_commission: 'Agent commission' } as Record<string, string> },
  ar: { title: 'المالية', text: 'الإيرادات حسب يوم استلام الفلوس. المستردات وعمولة الوكلاء بتتخصم.', from: 'من', to: 'إلى', show: 'عرض',
    none: 'مفيش فلوس متسجّلة في الفترة دي.', failed: 'ماقدرناش نعرض الإيرادات. راجع التواريخ (سنة بحد أقصى) وجرّب تاني.', plan: 'المالية مش ضمن باقتك. كلّم مالكي يفعّلوها.',
    total: 'صافي الإيرادات', bySource: 'حسب المصدر', byRoute: 'حسب الخط', byDay: 'حسب اليوم', source: 'المصدر', route: 'الخط', day: 'اليوم', amount: 'المبلغ', entries: 'العمليات', noRoute: 'بدون خط',
    src: { booking: 'الحجوزات', subscription: 'الاشتراكات', shuttle: 'الشاتل', agent: 'مبيعات الوكلاء', agent_refund: 'مستردات الوكلاء', agent_commission: 'عمولة الوكلاء' } as Record<string, string> },
} as const;
const money = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const th = 'px-3 py-2 font-medium';
const td = 'px-3 py-2 tabular-nums';

function Table({ title, head, rows }: { title: string; head: string; rows: { key: string; name: string; s: Slice }[] }) {
  const t = TEXT[useDsLang()];
  return (
    <section className="space-y-2">
      <h3 className="text-sm font-medium text-ink-secondary">{title}</h3>
      <div className="overflow-x-auto rounded-ds-md border border-line-default bg-surface-card">
        <table className="w-full text-sm">
          <thead className="text-ink-secondary"><tr><th scope="col" className={`${th} text-start`}>{head}</th><th scope="col" className={`${th} text-end`}>{t.amount}</th><th scope="col" className={`${th} text-end`}>{t.entries}</th></tr></thead>
          <tbody>{rows.map((x) => <tr key={x.key} className="border-t border-line-default"><td className="px-3 py-2"><bdi>{x.name}</bdi></td><td className={`${td} text-end ${x.s.amount < 0 ? 'text-status-error-fg' : ''}`} dir="ltr">{money(x.s.amount)}</td><td className={`${td} text-end`}>{x.s.entries}</td></tr>)}</tbody>
        </table>
      </div>
    </section>
  );
}

/** Plain GET form (no JS needed): the page reads ?from=&to= and loads revenue with the viewer's own permissions and plan. */
export function RevenueView({ data, from, to, state }: { data: CurrencyRevenue[]; from: string; to: string; state: 'ok' | 'failed' | 'plan' }) {
  const t = TEXT[useDsLang()];
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.text} />
      <FinanceTabs />
      {state === 'plan' ? <p role="status" className="rounded-ds-md border border-line-default bg-surface-card p-4 text-sm text-ink-secondary">{t.plan}</p> : (
        <>
          <form method="get" className="flex flex-wrap items-end gap-3">
            <label className="text-sm text-ink-secondary">{t.from}<input type="date" name="from" defaultValue={from} dir="ltr" className="mt-1 block rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary" /></label>
            <label className="text-sm text-ink-secondary">{t.to}<input type="date" name="to" defaultValue={to} dir="ltr" className="mt-1 block rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary" /></label>
            <button type="submit" className="rounded-ds-md border border-line-default px-3 py-2 text-sm text-ink-primary">{t.show}</button>
          </form>
          {state === 'failed' ? <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p> : data.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : data.map((c) => (
            <div key={c.currency} className="space-y-4">
              <p className="text-ink-secondary">{t.total} <span className="ms-2 text-2xl font-medium text-ink-primary tabular-nums" dir="ltr">{money(c.total)} {c.currency}</span></p>
              <div className="grid gap-4 lg:grid-cols-2">
                <Table title={t.bySource} head={t.source} rows={c.bySource.map((s) => ({ key: s.key, name: t.src[s.key] ?? s.key, s }))} />
                <Table title={t.byRoute} head={t.route} rows={c.byRoute.map((s) => ({ key: s.key, name: s.label ?? t.noRoute, s }))} />
              </div>
              <Table title={t.byDay} head={t.day} rows={c.byDay.map((s) => ({ key: s.key, name: s.key, s }))} />
            </div>
          ))}
        </>
      )}
    </div>
  );
}
