'use client';
import Link from 'next/link';
import { useState, useTransition } from 'react';
import { formatDateTime, formatMoney } from '@/ds/format';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { buttonClass } from '@/ds/primitives/button-class';
import { BackToShuttle } from '@/features/shuttle/BackToShuttle';
import { useDashLang } from '@/features/dashboard/lang';
import { newKey } from '@/features/shuttle-customer/ui/useShuttleAction';
import { collectLatePaymentAction, collectPaymentAction, voidPaymentAction } from '../actions';
import { CASH, cashError } from '../text';
import { PAYMENT_METHODS, type PaymentMethod, type PaymentRow, type Unpaid, type UnpaidRow } from '../types';

export type CashViewProps = { services: { id: string; name: string }[]; serviceId: string | null; unpaid: Unpaid | null; payments: PaymentRow[]; canConfig: boolean };
type Msg = { tone: 'success' | 'warning' | 'error'; text: string };

function useMoney() { const lang = useDashLang(); return (v: number) => formatMoney(v, 'EGP', lang); }

/** late: the ride's day is already reconciled, so the money is booked on the next open day (office only, no override). */
function CollectRow({ r, canConfig, late }: { r: UnpaidRow; canConfig: boolean; late: boolean }) {
  const lang = useDashLang(); const t = CASH[lang]; const money = useMoney();
  const [amount, setAmount] = useState(String(r.balance));
  const [method, setMethod] = useState<PaymentMethod>('cash');
  const [override, setOverride] = useState(false);
  const [msg, setMsg] = useState<Msg | null>(null);
  const [pending, start] = useTransition();
  const press = () => start(async () => {
    setMsg(null);
    const res = await (late ? collectLatePaymentAction : collectPaymentAction)({ bookingId: r.bookingId, amount: Number(amount), method, key: newKey(), ...(override && !late ? { override: true } : {}) });
    if (!res.ok) return setMsg({ tone: 'error', text: cashError(lang, res.code, res.detail) });
    setMsg(res.value.outcome === 'collected' ? { tone: 'success', text: t.collectedOk(money(res.value.amount ?? 0)) } : { tone: 'warning', text: t.outcome[res.value.outcome] });
  });
  return (
    <li className="space-y-2 rounded-xl border border-line-default p-3">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <p className="font-medium">{r.passenger ?? t.anonymous} <span className="text-[13px] text-ink-muted">· <span dir="ltr">{r.seats}</span> {t.seats}</span></p>
        <p className="text-sm">{t.run} <span dir="ltr">{r.runNo}</span> · {r.fromName} → {r.toName}</p>
      </div>
      <p className="text-sm text-ink-secondary">{t.due} {money(r.due)} · {t.collected} {money(r.collected)} · <span className="font-bold">{t.balance(money(r.balance))}</span></p>
      <div className="flex flex-wrap items-end gap-2">
        <label className="text-sm">{t.amountLabel}
          <input type="number" inputMode="decimal" min={0} step="0.01" dir="ltr" value={amount} onChange={(e) => setAmount(e.target.value)} className="mt-1 block w-28 rounded-xl border border-line-default bg-surface-card p-2" />
        </label>
        <label className="text-sm">{t.methodLabel}
          <select value={method} onChange={(e) => setMethod(e.target.value as PaymentMethod)} className="mt-1 block rounded-xl border border-line-default bg-surface-card p-2">
            {PAYMENT_METHODS.map((m) => <option key={m} value={m}>{t.method_[m]}</option>)}
          </select>
        </label>
        {canConfig && !late && <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={override} onChange={(e) => setOverride(e.target.checked)} />{t.override}</label>}
        <Button loading={pending} disabled={!(Number(amount) > 0)} onClick={press}>{t.collect}</Button>
      </div>
      {msg && <InlineAlert tone={msg.tone}>{msg.text}</InlineAlert>}
    </li>
  );
}

function VoidControl({ p }: { p: PaymentRow }) {
  const lang = useDashLang(); const t = CASH[lang];
  const [open, setOpen] = useState(false);
  const [reason, setReason] = useState('');
  const [msg, setMsg] = useState<Msg | null>(null);
  const [pending, start] = useTransition();
  const press = () => start(async () => {
    setMsg(null);
    const res = await voidPaymentAction({ paymentId: p.id, reason: reason.trim(), key: newKey() });
    if (!res.ok) return setMsg({ tone: 'error', text: cashError(lang, res.code, res.detail) });
    setMsg({ tone: res.value.outcome === 'voided' ? 'success' : 'warning', text: t.outcome[res.value.outcome] });
    if (res.value.outcome === 'voided') setOpen(false);
  });
  if (!open) return <div><Button variant="secondary" onClick={() => setOpen(true)}>{t.voidBtn}</Button>{msg && <InlineAlert tone={msg.tone}>{msg.text}</InlineAlert>}</div>;
  return (
    <div className="space-y-2">
      <label className="block text-sm">{t.voidReason}
        <input value={reason} onChange={(e) => setReason(e.target.value)} minLength={3} maxLength={300} className="mt-1 block w-full rounded-xl border border-line-default bg-surface-card p-2" />
      </label>
      <Button loading={pending} disabled={reason.trim().length < 3} onClick={press}>{t.voidConfirm}</Button>
      {msg && <InlineAlert tone={msg.tone}>{msg.text}</InlineAlert>}
    </div>
  );
}

export function CashView({ services, serviceId, unpaid, payments, canConfig }: CashViewProps) {
  const lang = useDashLang(); const t = CASH[lang]; const money = useMoney();
  const voided = new Set(payments.filter((p) => p.kind === 'void').map((p) => p.voidsPaymentId));
  return (
    <div className="space-y-6">
      <BackToShuttle lang={lang} serviceId={serviceId} />
      <h1 className="text-xl font-bold">{t.pageTitle}</h1>
      {services.length > 1 && (
        <nav aria-label={t.service}><ul className="flex flex-wrap gap-2">{services.map((s) => (
          <li key={s.id}><Link href={`/dashboard/shuttle/cash?service=${s.id}`} aria-current={s.id === serviceId ? 'page' : undefined} className={buttonClass(s.id === serviceId ? 'primary' : 'secondary', 'md', false)}>{s.name}</Link></li>))}
        </ul></nav>
      )}
      {!unpaid?.day ? <p className="text-ink-secondary">{t.noDay}</p> : (
        <>
          {unpaid.totals && (
            <dl className="grid gap-3 sm:grid-cols-4">
              {([['due', unpaid.totals.due], ['collected', unpaid.totals.collected], ['outstanding', unpaid.totals.outstanding]] as const).map(([k, v]) => (
                <div key={k} className="rounded-2xl border border-line-default bg-surface-card p-4"><dt className="text-[13px] text-ink-muted">{t[k]}</dt><dd className="text-lg font-bold">{money(v)}</dd></div>))}
              <div className="rounded-2xl border border-line-default bg-surface-card p-4"><dt className="text-[13px] text-ink-muted">{t.passBookings}</dt><dd dir="ltr" className="text-lg font-bold">{unpaid.totals.passBookings}</dd></div>
            </dl>
          )}
          <section aria-labelledby="bc-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-5">
            <h2 id="bc-t" className="font-bold">{t.byCollector}</h2>
            <p className="text-[13px] text-ink-muted">{t.byCollectorHint}</p>
            {unpaid.byCollector.length === 0 ? <p className="text-sm text-ink-secondary">{t.noCollector}</p> : (
              <ul className="space-y-1 text-sm">{unpaid.byCollector.map((c) => <li key={c.userId ?? 'x'}>{c.name ?? '—'}{c.role ? ` (${c.role})` : ''} · <span className="font-medium">{money(c.collected)}</span></li>)}</ul>
            )}
          </section>
          <section aria-labelledby="up-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-5">
            <h2 id="up-t" className="font-bold">{t.unpaidTitle} <span dir="ltr">({unpaid.unpaid.length})</span></h2>
            {unpaid.unpaid.length === 0 ? <p className="text-sm text-ink-secondary">{t.unpaidNone}</p> : <ul className="space-y-3">{unpaid.unpaid.map((r) => <CollectRow late={unpaid.day?.status === 'reconciled'} key={`${r.bookingId}-${r.collected}`} r={r} canConfig={canConfig} />)}</ul>}
          </section>
        </>
      )}
      <section aria-labelledby="lg-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-5">
        <h2 id="lg-t" className="font-bold">{t.ledger}</h2>
        {payments.length === 0 ? <p className="text-sm text-ink-secondary">{t.ledgerNone}</p> : (
          <ul className="space-y-2">{payments.map((p) => (
            <li key={p.id} className="flex flex-wrap items-start justify-between gap-3 rounded-xl border border-line-default p-3 text-sm">
              <div>
                <p className="font-medium">{p.kind === 'void' ? t.kindVoid : t.kindCollect} · {money(p.amount)} · {t.method_[p.method]}{p.override ? ' ⚑' : ''}</p>
                <p className="text-[13px] text-ink-muted">{formatDateTime(p.collectedAt, lang)} · {t.booking} <span dir="ltr">{p.bookingId.slice(0, 8)}</span>{p.reason ? ` · ${p.reason}` : ''}</p>
              </div>
              {p.kind === 'collect' && (voided.has(p.id) ? <p className="text-[13px] text-ink-muted">{t.voided}</p> : canConfig ? <VoidControl p={p} /> : null)}
            </li>))}
          </ul>
        )}
      </section>
    </div>
  );
}
