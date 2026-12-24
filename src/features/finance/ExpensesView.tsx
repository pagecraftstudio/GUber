'use client';
import { useRouter } from 'next/navigation';
import { useState, useTransition } from 'react';
import { useDsLang } from '@/ds/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { expenseAction, uploadReceiptAction } from './expense-actions';
import { FinanceTabs } from './FinanceTabs';
import { expenseTotals, type ExpenseRow } from './expenses';

const TEXT = {
  en: { title: 'Finance', text: 'Money spent on running the company. A mistake is voided, never edited, so the history stays whole.', from: 'From', to: 'To', show: 'Show',
    plan: 'Finance is not included in your plan. Ask MALAKY to enable it.', failed: 'Expenses could not be loaded. Check the dates (at most one year) and try again.', none: 'No expenses in this period.',
    total: 'Total spent', add: 'Add expense', category: 'Category', amount: 'Amount', date: 'Date', vendor: 'Paid to', note: 'Note', bus: 'Bus', route: 'Route', driver: 'Driver', any: 'None', save: 'Save',
    saved: 'Saved.', error: 'Could not save. Check the fields and try again.', void: 'Void', reason: 'Reason for voiding', confirm: 'Confirm void', voided: 'Voided', receipt: 'Receipt', attach: 'Attach receipt (image or PDF, up to 5 MB)',
    cats: 'Categories', catName: 'New category', accountCode: 'Accounting code', cancel: 'Cancel', col: { date: 'Date', cat: 'Category', paid: 'Paid to', link: 'Linked to', amt: 'Amount', rec: 'Receipts' } },
  ar: { title: 'المالية', text: 'الفلوس اللي بتتصرف على تشغيل الشركة. الغلط بيتلغي ومابيتعدلش، عشان السجل يفضل كامل.', from: 'من', to: 'إلى', show: 'عرض',
    plan: 'المالية مش ضمن باقتك. كلّم مالكي يفعّلوها.', failed: 'ماقدرناش نعرض المصروفات. راجع التواريخ (سنة بحد أقصى) وجرّب تاني.', none: 'مفيش مصروفات في الفترة دي.',
    total: 'إجمالي المصروف', add: 'إضافة مصروف', category: 'التصنيف', amount: 'المبلغ', date: 'التاريخ', vendor: 'مدفوع لـ', note: 'ملاحظة', bus: 'الأتوبيس', route: 'الخط', driver: 'السواق', any: 'مفيش', save: 'حفظ',
    saved: 'اتحفظ.', error: 'ماتحفظش. راجع الخانات وجرّب تاني.', void: 'إلغاء', reason: 'سبب الإلغاء', confirm: 'تأكيد الإلغاء', voided: 'ملغي', receipt: 'إيصال',
    attach: 'إرفاق إيصال (صورة أو PDF، لحد 5 ميجا)', cats: 'التصنيفات', catName: 'تصنيف جديد', accountCode: 'كود المحاسبة', cancel: 'تراجع', col: { date: 'التاريخ', cat: 'التصنيف', paid: 'مدفوع لـ', link: 'مربوط بـ', amt: 'المبلغ', rec: 'الإيصالات' } },
} as const;
const money = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const input = 'mt-1 block w-full rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary';
const btn = 'rounded-ds-md border border-line-default px-3 py-2 text-sm text-ink-primary disabled:opacity-60';
export type Option = { id: string; label: string };
export type ExpensesProps = { rows: ExpenseRow[]; categories: (Option & { active: boolean; accountCode: string | null })[]; buses: Option[]; routes: Option[]; drivers: Option[]; from: string; to: string; today: string; state: 'ok' | 'failed' | 'plan'; canWrite: boolean };

function Select({ name, label, options, required }: { name: string; label: string; options: Option[]; required?: boolean }) {
  const t = TEXT[useDsLang()];
  return <label className="text-sm text-ink-secondary">{label}<select name={name} required={required} className={input}>{!required && <option value="">{t.any}</option>}{options.map((o) => <option key={o.id} value={o.id}>{o.label}</option>)}</select></label>;
}

function AddForm(p: ExpensesProps) {
  const t = TEXT[useDsLang()];
  const router = useRouter();
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<string | null>(null);
  const submit = (f: FormData) => start(async () => {
    const s = (k: string) => String(f.get(k) ?? '');
    const r = await expenseAction({ op: 'add', category: s('category'), amount: s('amount'), spentOn: s('spentOn'), vendor: s('vendor'), note: s('note'), bus: s('bus'), route: s('route'), driver: s('driver') });
    setMsg(r.ok ? t.saved : t.error); if (r.ok) router.refresh();
  });
  return (
    <form action={submit} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-2 lg:grid-cols-4">
      <h3 className="text-sm font-medium sm:col-span-2 lg:col-span-4">{t.add}</h3>
      <Select name="category" label={t.category} options={p.categories.filter((c) => c.active)} required />
      <label className="text-sm text-ink-secondary">{t.amount}<input name="amount" type="number" step="0.01" min="0.01" required dir="ltr" className={input} /></label>
      <label className="text-sm text-ink-secondary">{t.date}<input name="spentOn" type="date" defaultValue={p.today} required dir="ltr" className={input} /></label>
      <label className="text-sm text-ink-secondary">{t.vendor}<input name="vendor" maxLength={120} className={input} /></label>
      <Select name="bus" label={t.bus} options={p.buses} />
      <Select name="route" label={t.route} options={p.routes} />
      <Select name="driver" label={t.driver} options={p.drivers} />
      <label className="text-sm text-ink-secondary">{t.note}<input name="note" maxLength={500} className={input} /></label>
      <div className="flex items-center gap-3 sm:col-span-2 lg:col-span-4"><button type="submit" disabled={pending} className={btn}>{t.save}</button>{msg && <p role="status" className="text-sm text-ink-secondary">{msg}</p>}</div>
    </form>
  );
}

function RowActions({ row, canWrite }: { row: ExpenseRow; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  const router = useRouter();
  const [pending, start] = useTransition();
  const [open, setOpen] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);
  if (!canWrite) return null;
  const upload = (f: FormData) => start(async () => { f.set('expense', row.id); const r = await uploadReceiptAction(f); setMsg(r.ok ? t.saved : t.error); if (r.ok) router.refresh(); });
  const doVoid = (f: FormData) => start(async () => { const r = await expenseAction({ op: 'void', id: row.id, reason: String(f.get('reason') ?? '') }); setMsg(r.ok ? t.saved : t.error); if (r.ok) router.refresh(); });
  return (
    <div className="mt-2 space-y-2">
      {!row.voided && row.receipts.length < 3 && (
        <form action={upload}><label className="text-xs text-ink-secondary">{t.attach}<input name="file" type="file" accept="image/png,image/jpeg,image/webp,application/pdf" required onChange={(e) => e.currentTarget.form?.requestSubmit()} disabled={pending} className="mt-1 block text-xs" /></label></form>
      )}
      {!row.voided && (open ? (
        <form action={doVoid} className="flex flex-wrap items-end gap-2">
          <label className="text-xs text-ink-secondary">{t.reason}<input name="reason" required minLength={3} maxLength={300} className={input} /></label>
          <button type="submit" disabled={pending} className={btn}>{t.confirm}</button><button type="button" onClick={() => setOpen(false)} className={btn}>{t.cancel}</button>
        </form>
      ) : <button type="button" onClick={() => setOpen(true)} className="text-xs text-status-error-fg underline">{t.void}</button>)}
      {msg && <p role="status" className="text-xs text-ink-secondary">{msg}</p>}
    </div>
  );
}

function Categories({ categories }: Pick<ExpensesProps, 'categories'>) {
  const t = TEXT[useDsLang()];
  const router = useRouter();
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<string | null>(null);
  const run = (raw: unknown) => start(async () => { const r = await expenseAction(raw); setMsg(r.ok ? t.saved : t.error); if (r.ok) router.refresh(); });
  return (
    <details className="rounded-ds-md border border-line-default bg-surface-card p-4">
      <summary className="cursor-pointer text-sm font-medium">{t.cats}</summary>
      <ul className="mt-3 space-y-2 text-sm">
        {categories.map((c) => (
          <li key={c.id} className="flex flex-wrap items-center gap-3"><bdi>{c.label}</bdi><span className="text-ink-secondary" dir="ltr">{c.accountCode ?? ''}</span>
            <button type="button" disabled={pending} onClick={() => run({ op: 'category', id: c.id, name: c.label, accountCode: c.accountCode ?? '', active: !c.active })} className="text-xs underline">{c.active ? t.void : t.save}</button></li>
        ))}
      </ul>
      <form action={(f) => run({ op: 'category', name: String(f.get('name') ?? ''), accountCode: String(f.get('code') ?? ''), active: true })} className="mt-3 flex flex-wrap items-end gap-2">
        <label className="text-xs text-ink-secondary">{t.catName}<input name="name" required maxLength={80} className={input} /></label>
        <label className="text-xs text-ink-secondary">{t.accountCode}<input name="code" maxLength={40} dir="ltr" className={input} /></label>
        <button type="submit" disabled={pending} className={btn}>{t.save}</button>
      </form>
      {msg && <p role="status" className="mt-2 text-xs text-ink-secondary">{msg}</p>}
    </details>
  );
}

export function ExpensesView(p: ExpensesProps) {
  const t = TEXT[useDsLang()];
  const totals = expenseTotals(p.rows);
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.text} />
      <FinanceTabs />
      {p.state === 'plan' ? <p role="status" className="rounded-ds-md border border-line-default bg-surface-card p-4 text-sm text-ink-secondary">{t.plan}</p> : (
        <>
          <form method="get" className="flex flex-wrap items-end gap-3">
            <label className="text-sm text-ink-secondary">{t.from}<input type="date" name="from" defaultValue={p.from} dir="ltr" className={input} /></label>
            <label className="text-sm text-ink-secondary">{t.to}<input type="date" name="to" defaultValue={p.to} dir="ltr" className={input} /></label>
            <button type="submit" className={btn}>{t.show}</button>
          </form>
          {p.canWrite && <AddForm {...p} />}
          {p.canWrite && <Categories categories={p.categories} />}
          {p.state === 'failed' ? <p role="alert" className="text-sm text-status-error-fg">{t.failed}</p> : p.rows.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : (
            <>
              {totals.map((x) => <p key={x.currency} className="text-ink-secondary">{t.total} <span className="ms-2 text-2xl font-medium text-ink-primary tabular-nums" dir="ltr">{money(x.total)} {x.currency}</span></p>)}
              <div className="overflow-x-auto rounded-ds-md border border-line-default bg-surface-card">
                <table className="w-full text-sm">
                  <thead className="text-ink-secondary"><tr>{(['date', 'cat', 'paid', 'link'] as const).map((k) => <th key={k} scope="col" className="px-3 py-2 text-start font-medium">{t.col[k]}</th>)}<th scope="col" className="px-3 py-2 text-end font-medium">{t.col.amt}</th></tr></thead>
                  <tbody>{p.rows.map((r) => (
                    <tr key={r.id} className={`border-t border-line-default align-top ${r.voided ? 'text-ink-secondary line-through' : ''}`}>
                      <td className="px-3 py-2 tabular-nums" dir="ltr">{r.spentOn}</td>
                      <td className="px-3 py-2"><bdi>{r.categoryName}</bdi>{r.voided && <span className="ms-2 text-xs no-underline">{t.voided}{r.voidReason ? `: ${r.voidReason}` : ''}</span>}</td>
                      <td className="px-3 py-2"><bdi>{r.vendor ?? ''}</bdi>{r.note && <p className="text-xs text-ink-secondary"><bdi>{r.note}</bdi></p>}
                        {r.receipts.map((x, i) => x.url && <a key={x.id} href={x.url} target="_blank" rel="noopener noreferrer" className="me-2 text-xs underline">{t.receipt} {i + 1}</a>)}
                        <RowActions row={r} canWrite={p.canWrite} /></td>
                      <td className="px-3 py-2"><bdi>{[r.busLabel, r.routeName].filter(Boolean).join(' · ')}</bdi></td>
                      <td className="px-3 py-2 text-end tabular-nums" dir="ltr">{money(r.amount)} {r.currency}</td>
                    </tr>))}</tbody>
                </table>
              </div>
            </>
          )}
        </>
      )}
    </div>
  );
}
