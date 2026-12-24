'use client';
import { useRouter } from 'next/navigation';
import { useState, useTransition } from 'react';
import { useDsLang } from '@/ds/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { FinanceTabs } from './FinanceTabs';
import { payrollAction } from './payroll-actions';
import type { PayRule, PayrollLine, PayrollRun } from './payroll';

const TEXT = {
  en: { title: 'Finance', text: 'Monthly driver pay: salary plus completed trips, bonuses, advances and deductions. A paid run writes one expense per driver.', month: 'Month', show: 'Show',
    plan: 'Finance is not included in your plan. Ask MALAKY to enable it.', failed: 'Payroll could not be loaded. Try again.', saved: 'Saved.', error: 'Could not save. Check the values (pay cannot go below zero) and try again.',
    noRun: 'No payroll run for this month.', create: 'Create run', refresh: 'Refresh from trips', approve: 'Approve run', pay: 'Mark paid', paidOn: 'Paid on', status: { draft: 'Draft', approved: 'Approved', paid: 'Paid' },
    total: 'Total to pay', rules: 'Pay rules', salary: 'Monthly salary', rate: 'Per trip', from: 'From', set: 'Save rule', noRule: 'No rule', inactive: 'inactive',
    col: { driver: 'Driver', salary: 'Salary', trips: 'Trips', bonus: 'Bonus', advance: 'Advance', deduction: 'Deduction', shuttle: 'Shuttle cash', net: 'Net', note: 'Note' }, save: 'Save',
    shuttleHint: 'Shuttle cash: signed reconcile difference this month (negative is short). Deduct by hand if you want.' },
  ar: { title: 'المالية', text: 'مرتبات السواقين الشهرية: المرتب + الرحلات المكتملة + المكافآت والسلف والخصومات. لما الدفعة تتسجّل مدفوعة بيتكتب مصروف لكل سواق.', month: 'الشهر', show: 'عرض',
    plan: 'المالية مش ضمن باقتك. كلّم مالكي يفعّلوها.', failed: 'ماقدرناش نعرض المرتبات. جرّب تاني.', saved: 'اتحفظ.', error: 'ماتحفظش. راجع القيم (الصافي مايقلش عن صفر) وجرّب تاني.',
    noRun: 'مفيش دفعة مرتبات للشهر ده.', create: 'إنشاء دفعة', refresh: 'تحديث من الرحلات', approve: 'اعتماد الدفعة', pay: 'تسجيل كمدفوعة', paidOn: 'تاريخ الدفع', status: { draft: 'مسودة', approved: 'معتمدة', paid: 'مدفوعة' },
    total: 'إجمالي المطلوب دفعه', rules: 'قواعد الأجر', salary: 'المرتب الشهري', rate: 'للرحلة', from: 'من', set: 'حفظ القاعدة', noRule: 'مفيش قاعدة', inactive: 'غير نشط',
    col: { driver: 'السواق', salary: 'المرتب', trips: 'الرحلات', bonus: 'مكافأة', advance: 'سلفة', deduction: 'خصم', shuttle: 'كاش الشاتل', net: 'الصافي', note: 'ملاحظة' }, save: 'حفظ',
    shuttleHint: 'كاش الشاتل: فرق التسوية الموقّعة في الشهر (السالب عجز). اخصمه بإيدك لو عايز.' },
} as const;
const money = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const input = 'mt-1 block w-full rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary';
const btn = 'rounded-ds-md border border-line-default px-3 py-2 text-sm text-ink-primary disabled:opacity-60';
export type PayrollProps = { run: PayrollRun | null; rules: PayRule[]; month: string; today: string; state: 'ok' | 'failed' | 'plan'; canWrite: boolean; canClose: boolean };

function useRun() {
  const t = TEXT[useDsLang()];
  const router = useRouter();
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<string | null>(null);
  return { pending, msg, run: (raw: unknown) => start(async () => { const r = await payrollAction(raw); setMsg(r.ok ? t.saved : t.error); if (r.ok) router.refresh(); }) };
}

function LineRow({ l, editable }: { l: PayrollLine; editable: boolean }) {
  const { pending, run } = useRun();
  const f = (k: string) => `l-${l.id}-${k}`;
  const save = (d: FormData) => run({ op: 'line', line: l.id, bonus: String(d.get('bonus') ?? 0), advance: String(d.get('advance') ?? 0), deduction: String(d.get('deduction') ?? 0), note: String(d.get('note') ?? '') });
  const t = TEXT[useDsLang()];
  const num = (k: string, v: number) => editable
    ? <input id={f(k)} form={f('form')} name={k} type="number" step="0.01" min="0" defaultValue={v} dir="ltr" aria-label={t.col[k as 'bonus']} className="w-24 rounded-ds-md border border-line-default bg-surface-card px-2 py-1 text-end tabular-nums" />
    : <span dir="ltr">{money(v)}</span>;
  return (
    <tr className="border-t border-line-default align-top">
      <td className="px-3 py-2"><bdi>{l.driverName}</bdi></td>
      <td className="px-3 py-2 text-end tabular-nums" dir="ltr">{money(l.salary)}</td>
      <td className="px-3 py-2 text-end tabular-nums" dir="ltr">{l.trips} × {money(l.rate)}</td>
      <td className="px-3 py-2 text-end tabular-nums">{num('bonus', l.bonus)}</td>
      <td className="px-3 py-2 text-end tabular-nums">{num('advance', l.advance)}</td>
      <td className="px-3 py-2 text-end tabular-nums">{num('deduction', l.deduction)}</td>
      <td className={`px-3 py-2 text-end tabular-nums ${l.shuttleDifference < 0 ? 'text-status-error-fg' : ''}`} dir="ltr">{money(l.shuttleDifference)}</td>
      <td className="px-3 py-2 text-end font-medium tabular-nums" dir="ltr">{money(l.net)}</td>
      <td className="px-3 py-2">{editable ? (<form id={f('form')} action={save} className="flex gap-2"><input name="note" defaultValue={l.note ?? ''} maxLength={300} aria-label={t.col.note} className="w-40 rounded-ds-md border border-line-default bg-surface-card px-2 py-1" /><button type="submit" disabled={pending} className={btn}>{t.save}</button></form>) : <bdi>{l.note ?? ''}</bdi>}</td>
    </tr>
  );
}

function Rules({ rules, today }: { rules: PayRule[]; today: string }) {
  const t = TEXT[useDsLang()];
  const { pending, msg, run } = useRun();
  return (
    <section className="space-y-2">
      <h3 className="text-sm font-medium text-ink-secondary">{t.rules}</h3>
      <div className="space-y-2">
        {rules.map((r) => (
          <form key={r.driverId} action={(d) => run({ op: 'rule', driver: r.driverId, salary: String(d.get('salary') ?? 0), rate: String(d.get('rate') ?? 0), from: String(d.get('from') ?? today) })}
            className="flex flex-wrap items-end gap-3 rounded-ds-md border border-line-default bg-surface-card p-3 text-sm">
            <span className="min-w-32 font-medium"><bdi>{r.driverName}</bdi>{!r.active && <span className="ms-2 text-xs text-ink-secondary">{t.inactive}</span>}</span>
            <label className="text-xs text-ink-secondary">{t.salary}<input name="salary" type="number" step="0.01" min="0" defaultValue={r.salary ?? 0} dir="ltr" className={input} /></label>
            <label className="text-xs text-ink-secondary">{t.rate}<input name="rate" type="number" step="0.01" min="0" defaultValue={r.rate ?? 0} dir="ltr" className={input} /></label>
            <label className="text-xs text-ink-secondary">{t.from}<input name="from" type="date" defaultValue={today} dir="ltr" className={input} /></label>
            <button type="submit" disabled={pending} className={btn}>{t.set}</button>
            {r.salary === null && <span className="text-xs text-ink-secondary">{t.noRule}</span>}
          </form>))}
      </div>
      {msg && <p role="status" className="text-xs text-ink-secondary">{msg}</p>}
    </section>
  );
}

export function PayrollView(p: PayrollProps) {
  const t = TEXT[useDsLang()];
  const { pending, msg, run } = useRun();
  const r = p.run;
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.text} />
      <FinanceTabs />
      {p.state === 'plan' ? <p role="status" className="rounded-ds-md border border-line-default bg-surface-card p-4 text-sm text-ink-secondary">{t.plan}</p> : p.state === 'failed' ? <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p> : (
        <>
          <form method="get" className="flex flex-wrap items-end gap-3">
            <label className="text-sm text-ink-secondary">{t.month}<input type="month" name="month" defaultValue={p.month.slice(0, 7)} dir="ltr" className={input} /></label>
            <button type="submit" className={btn}>{t.show}</button>
          </form>
          {!r ? (
            <div className="space-y-2"><p className="text-sm text-ink-secondary">{t.noRun}</p>{p.canWrite && <button type="button" disabled={pending} onClick={() => run({ op: 'create', month: p.month })} className={btn}>{t.create}</button>}</div>
          ) : (
            <section className="space-y-3">
              <p className="text-ink-secondary">{t.status[r.status]} · {t.total} <span className="ms-2 text-2xl font-medium text-ink-primary tabular-nums" dir="ltr">{money(r.total)} {r.currency}</span></p>
              <div className="overflow-x-auto rounded-ds-md border border-line-default bg-surface-card">
                <table className="w-full text-sm">
                  <thead className="text-ink-secondary"><tr>{(['driver', 'salary', 'trips', 'bonus', 'advance', 'deduction', 'shuttle', 'net', 'note'] as const).map((k) => <th key={k} scope="col" className={`px-3 py-2 font-medium ${k === 'driver' || k === 'note' ? 'text-start' : 'text-end'}`}>{t.col[k]}</th>)}</tr></thead>
                  <tbody>{r.lines.map((l) => <LineRow key={l.id} l={l} editable={p.canWrite && r.status === 'draft'} />)}</tbody>
                </table>
              </div>
              <p className="text-xs text-ink-secondary">{t.shuttleHint}</p>
              <div className="flex flex-wrap items-end gap-3">
                {p.canWrite && r.status === 'draft' && <button type="button" disabled={pending} onClick={() => run({ op: 'refresh', run: r.id })} className={btn}>{t.refresh}</button>}
                {p.canClose && r.status === 'draft' && <button type="button" disabled={pending} onClick={() => run({ op: 'approve', run: r.id })} className={btn}>{t.approve}</button>}
                {p.canClose && r.status === 'approved' && (
                  <form action={(d) => run({ op: 'pay', run: r.id, paidOn: String(d.get('paidOn') ?? p.today) })} className="flex items-end gap-2">
                    <label className="text-xs text-ink-secondary">{t.paidOn}<input name="paidOn" type="date" defaultValue={p.today} max={p.today} required dir="ltr" className={input} /></label>
                    <button type="submit" disabled={pending} className={btn}>{t.pay}</button>
                  </form>)}
                {r.status === 'paid' && r.paidOn && <p className="text-sm text-ink-secondary">{t.paidOn} <span dir="ltr">{r.paidOn}</span></p>}
              </div>
            </section>
          )}
          {p.canWrite && <Rules rules={p.rules} today={p.today} />}
          {msg && <p role="status" className="text-sm text-ink-secondary">{msg}</p>}
        </>
      )}
    </div>
  );
}
