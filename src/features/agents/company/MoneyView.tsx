'use client';
import { useState, useTransition } from 'react';
import { useDsLang } from '@/ds/lang';
import { Button } from '@/ds/primitives/Button';
import { AgentsTabs } from './AgentsTabs';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { agentMoneyAction } from './money-actions';
import type { SettlementRow, WalletRow } from './sales-data';

const TEXT = {
  en: { title: 'Agent money', text: 'Agent wallets and the settlements you prepare and pay with each agent.', wallets: 'Wallets', settlements: 'Settlements', none: 'Nothing here yet.', failed: 'Could not save. Check the dates, the exact amount and the reference, then try again.',
    available: 'Available', reserved: 'Reserved', create: 'New settlement', agreement: 'Agent', from: 'From', to: 'To', make: 'Create draft', close: 'Close', cancel: 'Cancel draft', pay: 'Record payment', ref: 'Payment reference', owes: 'The agent owes you', owed: 'You owe the agent', sales: 'Sales', commission: 'Commission', noAgents: 'No active agent agreement.',
    s: { draft: 'Draft', closed: 'Closed, waiting for payment', settled: 'Settled', cancelled: 'Cancelled' } },
  ar: { title: 'فلوس الوكلاء', text: 'محافظ الوكلاء والتسويات اللي بتجهزها وبتسددها مع كل وكيل.', wallets: 'المحافظ', settlements: 'التسويات', none: 'مفيش حاجة لسه.', failed: 'ماقدرناش نحفظ. راجع التواريخ والمبلغ بالظبط والمرجع وجرّب تاني.',
    available: 'المتاح', reserved: 'المحجوز', create: 'تسوية جديدة', agreement: 'الوكيل', from: 'من', to: 'إلى', make: 'إنشاء مسودة', close: 'إغلاق', cancel: 'إلغاء المسودة', pay: 'تسجيل الدفع', ref: 'مرجع الدفع', owes: 'الوكيل عليه لك', owed: 'عليك للوكيل', sales: 'المبيعات', commission: 'العمولة', noAgents: 'مفيش اتفاق وكيل نشط.',
    s: { draft: 'مسودة', closed: 'مغلقة، منتظرة الدفع', settled: 'تمت التسوية', cancelled: 'ملغية' } },
} as const;
const egp = (n: number) => `${n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} EGP`;
const input = 'rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-sm text-ink-primary';

function Actions({ s, canWrite }: { s: SettlementRow; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  const [pending, start] = useTransition();
  const [ref, setRef] = useState('');
  const [failed, setFailed] = useState(false);
  if (!canWrite || (s.status !== 'draft' && s.status !== 'closed')) return null;
  const run = (p: Parameters<typeof agentMoneyAction>[0]) => start(async () => { setFailed(!(await agentMoneyAction(p)).ok); });
  return (
    <div className="flex flex-wrap items-end gap-2">
      {s.status === 'draft' ? <><Button disabled={pending} onClick={() => run({ op: 'close', id: s.id })}>{t.close}</Button><Button variant="secondary" disabled={pending} onClick={() => run({ op: 'cancel', id: s.id })}>{t.cancel}</Button></> : (
        <><input aria-label={t.ref} placeholder={t.ref} value={ref} maxLength={120} onChange={(e) => setRef(e.target.value)} className={input} />
          <Button disabled={pending || ref.trim().length < 3} onClick={() => run({ op: 'pay', id: s.id, reference: ref, amount: Math.abs(s.netDue) })}>{t.pay} · {egp(Math.abs(s.netDue))}</Button></>
      )}
      {failed ? <p role="alert" className="w-full text-sm text-status-error-fg">{t.failed}</p> : null}
    </div>
  );
}

function CreateForm({ agreements }: { agreements: { id: string; name: string }[] }) {
  const t = TEXT[useDsLang()];
  const [pending, start] = useTransition();
  const [failed, setFailed] = useState(false);
  if (agreements.length === 0) return <p className="text-sm text-ink-secondary">{t.noAgents}</p>;
  return (
    <form className="flex flex-wrap items-end gap-3 rounded-ds-md border border-line-default bg-surface-card p-4" onSubmit={(e) => {
      e.preventDefault();
      const f = new FormData(e.currentTarget);
      start(async () => { setFailed(!(await agentMoneyAction({ op: 'create', agreementId: String(f.get('a')), start: String(f.get('s')), end: String(f.get('e')) })).ok); });
    }}>
      <label className="text-sm text-ink-secondary">{t.agreement}<select name="a" required className={`${input} mt-1 block`}>{agreements.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}</select></label>
      <label className="text-sm text-ink-secondary">{t.from}<input name="s" type="date" required dir="ltr" className={`${input} mt-1 block`} /></label>
      <label className="text-sm text-ink-secondary">{t.to}<input name="e" type="date" required dir="ltr" className={`${input} mt-1 block`} /></label>
      <Button type="submit" disabled={pending}>{t.make}</Button>
      {failed ? <p role="alert" className="w-full text-sm text-status-error-fg">{t.failed}</p> : null}
    </form>
  );
}

export function MoneyView({ wallets, settlements, agreements, canWrite }: { wallets: WalletRow[]; settlements: SettlementRow[]; agreements: { id: string; name: string }[]; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  return (
    <>
      <AgentsTabs />
      <PageHeaderMasar title={t.title} description={t.text} />
      <section className="space-y-3"><h2 className="text-lg font-medium text-ink-primary">{t.wallets}</h2>
        {wallets.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : (
          <ul className="space-y-3">{wallets.map((w) => <li key={w.id} className="rounded-ds-md border border-line-default bg-surface-card p-4"><p className="font-medium"><bdi>{w.agent}</bdi></p><p className="text-sm text-ink-secondary tabular-nums">{t.available} {egp(w.available)} · {t.reserved} {egp(w.reserved)}</p></li>)}</ul>)}
      </section>
      <section className="mt-6 space-y-3"><h2 className="text-lg font-medium text-ink-primary">{t.settlements}</h2>
        {canWrite ? <CreateForm agreements={agreements} /> : null}
        {settlements.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : (
          <ul className="space-y-3">{settlements.map((s) => (
            <li key={s.id} className="space-y-2 rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium"><bdi>{s.agent}</bdi> · <span dir="ltr" className="tabular-nums">{s.from} → {s.to}</span><span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{t.s[s.status as keyof typeof t.s] ?? s.status}</span></p>
              <p className="text-sm text-ink-secondary tabular-nums">{t.sales} {egp(s.gross)} · {t.commission} {egp(s.commission)} · {s.netDue >= 0 ? `${t.owes} ${egp(s.netDue)}` : `${t.owed} ${egp(-s.netDue)}`}{s.reference ? ` · ${s.reference}` : ''}</p>
              <Actions s={s} canWrite={canWrite} />
            </li>))}</ul>)}
      </section>
    </>
  );
}
