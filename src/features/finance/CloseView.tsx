'use client';
import { useRouter } from 'next/navigation';
import { useState, useTransition } from 'react';
import { useDsLang } from '@/ds/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { closeAction } from './close-actions';
import { FinanceTabs } from './FinanceTabs';

const TEXT = {
  en: { title: 'Finance', text: 'Close a finished month to freeze its expenses and payroll, then export for your accountant.', plan: 'Finance is not included in your plan. Ask MALAKY to enable it.', failed: 'Could not load. Try again.',
    closedThrough: 'Closed through', none: 'Nothing is closed yet.', closeMonth: 'Close month', month: 'Month', close: 'Close', reopen: 'Reopen the latest month', reason: 'Reason', saved: 'Saved.', error: 'Could not save. The month must be finished and after the last closed month.',
    rule: 'A closed month cannot get new expenses or payroll. Voiding one of its expenses is recorded in the first open day, so closed numbers never move.', history: 'History', closeK: 'Closed', reopenK: 'Reopened',
    export: 'Export', from: 'From', to: 'To', xlsx: 'Download Excel', report: 'Open printable report (PDF)' },
  ar: { title: 'المالية', text: 'اقفل الشهر المنتهي عشان تثبّت مصروفاته ومرتباته، وبعدين صدّر للمحاسب.', plan: 'المالية مش ضمن باقتك. كلّم مالكي يفعّلوها.', failed: 'ماقدرناش نحمّل. جرّب تاني.',
    closedThrough: 'مقفول لحد', none: 'مفيش حاجة مقفولة لسه.', closeMonth: 'قفل شهر', month: 'الشهر', close: 'قفل', reopen: 'إعادة فتح آخر شهر', reason: 'السبب', saved: 'اتحفظ.', error: 'ماتحفظش. الشهر لازم يكون خلص وبعد آخر شهر مقفول.',
    rule: 'الشهر المقفول مايقبلش مصروفات ولا مرتبات جديدة. إلغاء مصروف فيه بيتسجّل في أول يوم مفتوح، فأرقام الشهر المقفول ماتتغيرش.', history: 'السجل', closeK: 'اتقفل', reopenK: 'اتفتح',
    export: 'تصدير', from: 'من', to: 'إلى', xlsx: 'تحميل Excel', report: 'فتح التقرير للطباعة (PDF)' },
} as const;
const input = 'mt-1 block rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary';
const btn = 'rounded-ds-md border border-line-default px-3 py-2 text-sm text-ink-primary disabled:opacity-60';
export type CloseRow = { kind: 'close' | 'reopen'; closedThrough: string | null; reason: string | null; at: string; current: boolean };
export type CloseProps = { rows: CloseRow[]; from: string; to: string; maxMonth: string; state: 'ok' | 'failed' | 'plan'; canClose: boolean; canExport: boolean };

export function CloseView(p: CloseProps) {
  const t = TEXT[useDsLang()];
  const router = useRouter();
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<string | null>(null);
  const run = (raw: unknown) => start(async () => { const r = await closeAction(raw); setMsg(r.ok ? t.saved : t.error); if (r.ok) router.refresh(); });
  const cur = p.rows.find((r) => r.current)?.closedThrough ?? null;
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.text} />
      <FinanceTabs />
      {p.state === 'plan' ? <p role="status" className="rounded-ds-md border border-line-default bg-surface-card p-4 text-sm text-ink-secondary">{t.plan}</p> : p.state === 'failed' ? <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p> : (
        <>
          <p className="text-ink-secondary">{t.closedThrough} <span className="ms-2 text-xl font-medium text-ink-primary" dir="ltr">{cur ?? t.none}</span></p>
          <p className="text-xs text-ink-secondary">{t.rule}</p>
          {p.canClose && (
            <div className="flex flex-wrap items-end gap-6">
              <form action={(d) => run({ op: 'close', month: String(d.get('month') ?? '') })} className="flex items-end gap-2">
                <label className="text-sm text-ink-secondary">{t.month}<input type="month" name="month" required max={p.maxMonth} dir="ltr" className={input} /></label>
                <button type="submit" disabled={pending} className={btn}>{t.close}</button>
              </form>
              {cur && (
                <form action={(d) => run({ op: 'reopen', reason: String(d.get('reason') ?? '') })} className="flex items-end gap-2">
                  <label className="text-sm text-ink-secondary">{t.reason}<input name="reason" required minLength={3} maxLength={300} className={input} /></label>
                  <button type="submit" disabled={pending} className={btn}>{t.reopen}</button>
                </form>)}
            </div>)}
          {msg && <p role="status" className="text-sm text-ink-secondary">{msg}</p>}
          {p.canExport && (
            <section className="space-y-2">
              <h3 className="text-sm font-medium text-ink-secondary">{t.export}</h3>
              <form method="get" action="/dashboard/finance/export" className="flex flex-wrap items-end gap-3">
                <label className="text-sm text-ink-secondary">{t.from}<input type="date" name="from" defaultValue={p.from} dir="ltr" className={input} /></label>
                <label className="text-sm text-ink-secondary">{t.to}<input type="date" name="to" defaultValue={p.to} dir="ltr" className={input} /></label>
                <button type="submit" className={btn}>{t.xlsx}</button>
                <button type="submit" formAction="/dashboard/finance/report" formTarget="_blank" className={btn}>{t.report}</button>
              </form>
            </section>)}
          {p.rows.length > 0 && (
            <section className="space-y-1"><h3 className="text-sm font-medium text-ink-secondary">{t.history}</h3>
              <ul className="space-y-1 text-sm">{p.rows.map((r, i) => <li key={i}><span className="text-ink-secondary" dir="ltr">{r.at.slice(0, 10)}</span> · {r.kind === 'close' ? t.closeK : t.reopenK} <span dir="ltr">{r.closedThrough ?? ''}</span>{r.reason && <> · <bdi>{r.reason}</bdi></>}</li>)}</ul></section>)}
        </>
      )}
    </div>
  );
}
