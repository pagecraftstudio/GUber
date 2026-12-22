'use client';
import { useState, useTransition } from 'react';
import { useDsLang } from '@/ds/lang';
import { Button } from '@/ds/primitives/Button';
import { AgentsTabs } from './AgentsTabs';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { agentMoneyAction } from './money-actions';
import type { RefundRow, SaleRow } from './sales-data';

const TEXT = {
  en: { title: 'Agent sales', text: 'Booking requests and refund requests from your sales agents.', requests: 'Booking requests', refunds: 'Refund requests', none: 'Nothing here yet.',
    approve: 'Approve', reject: 'Reject', reason: 'Reason (required to reject)', failed: 'Could not save. Refresh and try again.', held: 'Seats held until', policy: 'Policy allows', before: 'h before departure', agent: 'Agent', cash: 'Cash', prepaid: 'Prepaid wallet', note: 'Agent note',
    s: { pending_approval: 'Waiting for you', approved_awaiting_payment: 'Approved, waiting for payment', confirmed: 'Paid and confirmed', rejected: 'Rejected', expired: 'Expired', cancelled: 'Cancelled', requested: 'Waiting for you', completed: 'Refunded' } },
  ar: { title: 'مبيعات الوكلاء', text: 'طلبات الحجز وطلبات الاسترداد من وكلاء البيع.', requests: 'طلبات الحجز', refunds: 'طلبات الاسترداد', none: 'مفيش حاجة لسه.',
    approve: 'موافقة', reject: 'رفض', reason: 'السبب (مطلوب عند الرفض)', failed: 'ماقدرناش نحفظ. حدّث الصفحة وجرّب تاني.', held: 'المقاعد محجوزة لحد', policy: 'السياسة بتسمح بـ', before: 'ساعة قبل الرحلة', agent: 'الوكيل', cash: 'كاش', prepaid: 'محفظة مدفوعة مسبقًا', note: 'ملاحظة الوكيل',
    s: { pending_approval: 'منتظر ردك', approved_awaiting_payment: 'تمت الموافقة، منتظر الدفع', confirmed: 'مدفوع ومؤكد', rejected: 'مرفوض', expired: 'منتهي', cancelled: 'ملغي', requested: 'منتظر ردك', completed: 'تم الاسترداد' } },
} as const;
const egp = (n: number) => `${n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} EGP`;
const when = (iso: string) => new Date(iso).toLocaleString('en-GB', { timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short' });

function Decide({ op, id, canWrite }: { op: 'booking' | 'refund'; id: string; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  const [pending, start] = useTransition();
  const [reason, setReason] = useState('');
  const [failed, setFailed] = useState(false);
  if (!canWrite) return null;
  const run = (approve: boolean) => start(async () => { setFailed(!(await agentMoneyAction({ op, id, approve, reason })).ok); });
  return (
    <div className="flex flex-wrap items-end gap-2">
      <input aria-label={t.reason} placeholder={t.reason} value={reason} maxLength={500} onChange={(e) => setReason(e.target.value)} className="w-56 rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-sm text-ink-primary" />
      <Button disabled={pending} onClick={() => run(true)}>{t.approve}</Button>
      <Button variant="secondary" disabled={pending || !reason.trim()} onClick={() => run(false)}>{t.reject}</Button>
      {failed ? <p role="alert" className="w-full text-sm text-status-error-fg">{t.failed}</p> : null}
    </div>
  );
}
const Pill = ({ children }: { children: string }) => <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{children}</span>;

export function SalesView({ sales, refunds, canWrite }: { sales: SaleRow[]; refunds: RefundRow[]; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  const label = (s: string) => t.s[s as keyof typeof t.s] ?? s;
  return (
    <>
      <AgentsTabs />
      <PageHeaderMasar title={t.title} description={t.text} />
      <section className="space-y-3"><h2 className="text-lg font-medium text-ink-primary">{t.refunds}</h2>
        {refunds.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : (
          <ul className="space-y-3">{refunds.map((r) => (
            <li key={r.id} className="space-y-2 rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium"><span dir="ltr">{r.reference}</span><Pill>{label(r.status)}</Pill></p>
              <p className="text-sm text-ink-secondary tabular-nums">{t.agent}: <bdi>{r.agent}</bdi> · {egp(r.amount)} · {t.policy} {egp(r.allowed)} ({r.windowHours} {t.before})</p>
              {r.reason ? <p className="text-sm text-ink-secondary">{t.note}: <bdi>{r.reason}</bdi></p> : null}
              {r.status === 'requested' ? <Decide op="refund" id={r.id} canWrite={canWrite} /> : r.decision ? <p className="text-sm text-ink-secondary"><bdi>{r.decision}</bdi></p> : null}
            </li>))}</ul>)}
      </section>
      <section className="mt-6 space-y-3"><h2 className="text-lg font-medium text-ink-primary">{t.requests}</h2>
        {sales.length === 0 ? <p className="text-sm text-ink-secondary">{t.none}</p> : (
          <ul className="space-y-3">{sales.map((s) => (
            <li key={s.id} className="space-y-2 rounded-ds-md border border-line-default bg-surface-card p-4">
              <p className="text-base font-medium"><span dir="ltr">{s.reference}</span><Pill>{label(s.status)}</Pill><Pill>{s.mode === 'prepaid' ? t.prepaid : t.cash}</Pill></p>
              <p className="text-sm text-ink-secondary tabular-nums"><bdi>{s.customer}</bdi> · {t.agent}: <bdi>{s.agent} / {s.branch}</bdi> · <bdi>{s.route}</bdi> · {when(s.departureAt)} · {s.seats} · {egp(s.total)}</p>
              {s.status === 'approved_awaiting_payment' && s.holdExpiresAt ? <p className="text-sm text-ink-secondary">{t.held} {when(s.holdExpiresAt)}</p> : null}
              {s.status === 'pending_approval' ? <Decide op="booking" id={s.id} canWrite={canWrite} /> : s.reason ? <p className="text-sm text-ink-secondary"><bdi>{s.reason}</bdi></p> : null}
            </li>))}</ul>)}
      </section>
    </>
  );
}
