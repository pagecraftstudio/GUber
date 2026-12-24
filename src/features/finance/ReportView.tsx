'use client';
import { useDsLang } from '@/ds/lang';
import { summarize, type ExportData } from './export';

const TEXT = {
  en: { title: 'Finance report', period: 'Period', revenue: 'Revenue', expenses: 'Expenses', net: 'Net', payroll: 'Driver payroll (inside expenses once paid)', bySource: 'Revenue by source', byCat: 'Expenses by category', code: 'Account code', print: 'Print or save as PDF',
    amount: 'Amount', failed: 'The report could not be loaded. Check the dates (at most one year) and your plan.',
    src: { booking: 'Bookings', subscription: 'Subscriptions', shuttle: 'Shuttle', agent: 'Agent sales', agent_refund: 'Agent refunds', agent_commission: 'Agent commission' } as Record<string, string> },
  ar: { title: 'تقرير المالية', period: 'الفترة', revenue: 'الإيرادات', expenses: 'المصروفات', net: 'الصافي', payroll: 'مرتبات السواقين (داخل المصروفات بعد الدفع)', bySource: 'الإيراد حسب المصدر', byCat: 'المصروفات حسب التصنيف', code: 'كود المحاسبة', print: 'طباعة أو حفظ PDF',
    amount: 'المبلغ', failed: 'ماقدرناش نعرض التقرير. راجع التواريخ (سنة بحد أقصى) وباقتك.',
    src: { booking: 'الحجوزات', subscription: 'الاشتراكات', shuttle: 'الشاتل', agent: 'مبيعات الوكلاء', agent_refund: 'مستردات الوكلاء', agent_commission: 'عمولة الوكلاء' } as Record<string, string> },
} as const;
const money = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

/** A clean, printable page: the browser's "Save as PDF" renders Arabic correctly, which a server-side PDF library would not without bundled fonts and shaping. */
export function ReportView({ data }: { data: ExportData | null }) {
  const t = TEXT[useDsLang()];
  if (!data) return <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p>;
  return (
    <div className="space-y-6 print:text-black">
      <div className="flex items-start justify-between gap-3"><div><h1 className="text-2xl font-medium">{t.title}</h1><p className="text-sm text-ink-secondary">{t.period} <span dir="ltr">{data.from} → {data.to}</span></p></div>
        <button type="button" onClick={() => window.print()} className="rounded-ds-md border border-line-default px-3 py-2 text-sm print:hidden">{t.print}</button></div>
      {summarize(data).map((c) => (
        <section key={c.currency} className="space-y-3 break-inside-avoid">
          <h2 className="text-lg font-medium" dir="ltr">{c.currency}</h2>
          <dl className="grid max-w-md grid-cols-[1fr_auto] gap-x-6 gap-y-1 text-sm tabular-nums">
            {([[t.revenue, c.revenue], [t.expenses, c.expenses], [t.net, c.net], [t.payroll, c.payrollNet]] as const).map(([k, v]) => <div key={k} className="contents"><dt className="text-ink-secondary">{k}</dt><dd className="text-end font-medium" dir="ltr">{money(v)}</dd></div>)}
          </dl>
          <div className="grid gap-4 md:grid-cols-2">
            <table className="w-full text-sm"><caption className="pb-1 text-start text-ink-secondary">{t.bySource}</caption><tbody>{c.revenueBySource.map((r) => <tr key={r.key} className="border-t border-line-default"><td className="py-1">{t.src[r.key] ?? r.key}</td><td className="py-1 text-end tabular-nums" dir="ltr">{money(r.amount)}</td></tr>)}</tbody></table>
            <table className="w-full text-sm"><caption className="pb-1 text-start text-ink-secondary">{t.byCat}</caption><tbody>{c.expensesByCategory.map((r) => <tr key={r.key} className="border-t border-line-default"><td className="py-1"><bdi>{r.key}</bdi></td><td className="py-1 text-ink-secondary" dir="ltr">{r.accountCode ?? ''}</td><td className="py-1 text-end tabular-nums" dir="ltr">{money(r.amount)}</td></tr>)}</tbody></table>
          </div>
        </section>
      ))}
    </div>
  );
}
