'use client';
import { useState, useTransition } from 'react';
import { formatMoney, type Lang } from '@/ds/format';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { newKey } from '@/features/shuttle-customer/ui/useShuttleAction';
import { collectPaymentAction } from '../actions';
import { CASH, cashError } from '../text';
import { PAYMENT_METHODS, type DriverCash, type DriverCashRow, type PaymentMethod } from '../types';

type Msg = { tone: 'success' | 'warning' | 'error'; text: string };

/**
 * The driver's "fares to collect" card. Pass rides never appear (the database leaves them out). The key is made when the press happens, so a double tap
 * on the same render replays one payment; the server answer is the only thing shown as paid.
 */
function Row({ lang, r }: { lang: Lang; r: DriverCashRow }) {
  const t = CASH[lang];
  const [amount, setAmount] = useState(String(r.balance));
  const [method, setMethod] = useState<PaymentMethod>('cash');
  const [msg, setMsg] = useState<Msg | null>(null);
  const [pending, start] = useTransition();
  const money = (v: number) => formatMoney(v, 'EGP', lang);
  const press = () => start(async () => {
    setMsg(null);
    const res = await collectPaymentAction({ bookingId: r.bookingId, amount: Number(amount), method, key: newKey() });
    if (!res.ok) return setMsg({ tone: 'error', text: cashError(lang, res.code, res.detail) });
    const a = res.value;
    setMsg(a.outcome === 'collected' ? { tone: 'success', text: t.collectedOk(money(a.amount ?? 0)) } : { tone: 'warning', text: t.outcome[a.outcome] });
  });
  return (
    <li className="space-y-2 rounded-xl border border-line-default p-3">
      <p className="text-sm"><span className="font-medium">{r.passenger ?? t.anonymous}</span> · {r.toName} · {r.dueNow ? t.dueNow : t.onBoard}</p>
      <p className="text-sm text-ink-secondary">{t.balance(money(r.balance))}</p>
      {r.balance > 0 && (
        <div className="flex flex-wrap items-end gap-2">
          <label className="text-sm">{t.amountLabel}
            <input type="number" inputMode="decimal" min={0} step="0.01" dir="ltr" value={amount} onChange={(e) => setAmount(e.target.value)} className="mt-1 block w-28 rounded-xl border border-line-default bg-surface-card p-2" />
          </label>
          <label className="text-sm">{t.methodLabel}
            <select value={method} onChange={(e) => setMethod(e.target.value as PaymentMethod)} className="mt-1 block rounded-xl border border-line-default bg-surface-card p-2">
              {PAYMENT_METHODS.map((m) => <option key={m} value={m}>{t.method_[m]}</option>)}
            </select>
          </label>
          <Button loading={pending} disabled={!(Number(amount) > 0)} onClick={press}>{t.collect}</Button>
        </div>
      )}
      {msg && <InlineAlert tone={msg.tone}>{msg.text}</InlineAlert>}
    </li>
  );
}

export function DriverCashCard({ lang, cash }: { lang: Lang; cash: DriverCash }) {
  const t = CASH[lang];
  return (
    <section aria-labelledby="cash-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-4">
      <h2 id="cash-t" className="font-bold">{t.cashTitle}</h2>
      {cash.rows.length === 0 ? <p className="text-sm text-ink-secondary">{t.cashNone}</p> : <ul className="space-y-2">{cash.rows.map((r) => <Row key={`${r.bookingId}-${r.collected}`} lang={lang} r={r} />)}</ul>}
      <details className="text-sm">
        <summary className="cursor-pointer font-medium">{t.noRideTitle}</summary>
        <p className="mt-1 text-ink-secondary">{t.noRideBody}</p>
      </details>
    </section>
  );
}
