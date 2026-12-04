'use client';
import Link from 'next/link';
import { useState, useTransition } from 'react';
import { formatMoney } from '@/ds/format';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { buttonClass } from '@/ds/primitives/button-class';
import { useDashLang } from '@/features/dashboard/lang';
import { BackToShuttle } from '@/features/shuttle/BackToShuttle';
import { EarlierOpenDays } from '@/features/shuttle/EarlierOpenDays';
import { closeDayAction, reconcileDayAction } from '../actions';
import { CLOSE, closeError } from '../text';
import type { Attention, DayLedger, ExpectedLine, Reconciliation } from '../types';

export type CloseViewProps = { services: { id: string; name: string }[]; serviceId: string | null; ledger: DayLedger | null; canClose: boolean; canReconcile: boolean; attention: Attention | null; earlier?: string[] };
type Msg = { tone: 'success' | 'warning' | 'error'; text: string };
const lineKey = (l: ExpectedLine) => `${l.collectorId ?? ''}|${l.method}`;

function useMoney() { const lang = useDashLang(); return (v: number) => formatMoney(v, 'EGP', lang); }

function Reconciled({ r }: { r: Reconciliation }) {
  const lang = useDashLang(); const t = CLOSE[lang]; const money = useMoney();
  return (
    <section aria-labelledby="rc-d" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-5">
      <h2 id="rc-d" className="font-bold">{t.doneTitle}{r.reconciledBy ? ` ${t.by} ${r.reconciledBy}` : ''}</h2>
      <ul className="space-y-1 text-sm">{r.lines.map((l) => (
        <li key={lineKey(l)}>{l.name ?? t.anonymous} · {t.method_[l.method]} · {t.expected} {money(l.expected)} · {t.declared} {money(l.declared)} · <span className="font-medium">{t.difference} {money(l.difference)}</span></li>
      ))}</ul>
      {r.note && <p className="text-sm text-ink-secondary">{t.note}: {r.note}</p>}
    </section>
  );
}

function ReconcileForm({ dayId, expected }: { dayId: string; expected: ExpectedLine[] }) {
  const lang = useDashLang(); const t = CLOSE[lang]; const money = useMoney();
  const [vals, setVals] = useState<Record<string, string>>(() => Object.fromEntries(expected.map((l) => [lineKey(l), String(l.expected)])));
  const [note, setNote] = useState('');
  const [msg, setMsg] = useState<Msg | null>(null);
  const [pending, start] = useTransition();
  const valid = expected.every((l) => vals[lineKey(l)] !== '' && Number(vals[lineKey(l)]) >= 0);
  const press = () => start(async () => {
    setMsg(null);
    const res = await reconcileDayAction({ dayId, declared: expected.map((l) => ({ collectorId: l.collectorId, method: l.method, amount: Number(vals[lineKey(l)]) })), ...(note.trim() ? { note: note.trim() } : {}) });
    if (!res.ok) return setMsg({ tone: 'error', text: closeError(lang, res.code, res.detail) });
    setMsg({ tone: res.value.outcome === 'reconciled' ? 'success' : 'warning', text: t.reconcileOutcome[res.value.outcome] ?? t.reconcileOutcome.unknown ?? "" });
  });
  return (
    <section aria-labelledby="rc-t" className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-5">
      <h2 id="rc-t" className="font-bold">{t.cashTitle}</h2>
      <p className="text-[13px] text-ink-muted">{t.cashHint}</p>
      {expected.length === 0 ? <p className="text-sm text-ink-secondary">{t.noLines}</p> : (
        <ul className="space-y-2">{expected.map((l) => (
          <li key={lineKey(l)} className="flex flex-wrap items-end justify-between gap-2 rounded-xl border border-line-default p-3 text-sm">
            <p className="font-medium">{l.name ?? t.anonymous} · {t.method_[l.method]} <span className="text-ink-muted">· {t.expected} {money(l.expected)}</span></p>
            <label>{t.declared}
              <input type="number" inputMode="decimal" min={0} step="0.01" dir="ltr" value={vals[lineKey(l)] ?? ''} onChange={(e) => setVals((v) => ({ ...v, [lineKey(l)]: e.target.value }))} className="mt-1 block w-28 rounded-xl border border-line-default bg-surface-card p-2" />
            </label>
          </li>
        ))}</ul>
      )}
      <label className="block text-sm">{t.note} <span className="text-[13px] text-ink-muted">({t.noteHint})</span>
        <input value={note} onChange={(e) => setNote(e.target.value)} maxLength={300} className="mt-1 block w-full rounded-xl border border-line-default bg-surface-card p-2" />
      </label>
      <Button loading={pending} disabled={!valid} onClick={press}>{t.reconcileBtn}</Button>
      {msg && <InlineAlert tone={msg.tone}>{msg.text}</InlineAlert>}
    </section>
  );
}

function CloseBox({ ledger }: { ledger: DayLedger }) {
  const lang = useDashLang(); const t = CLOSE[lang];
  const [msg, setMsg] = useState<Msg | null>(null);
  const [blockers, setBlockers] = useState(ledger.blockers);
  const [pending, start] = useTransition();
  const press = () => start(async () => {
    setMsg(null);
    const res = await closeDayAction(ledger.day.id);
    if (!res.ok) return setMsg({ tone: 'error', text: closeError(lang, res.code, res.detail) });
    if (res.value.blockers) setBlockers(res.value.blockers);
    setMsg({ tone: res.value.outcome === 'closed' ? 'success' : 'warning', text: t.closeOutcome[res.value.outcome] ?? t.closeOutcome.unknown ?? "" });
  });
  const b = blockers; const items = b ? [b.sessionsLive && t.blockers.sessionsLive(b.sessionsLive), b.legsInTransit && t.blockers.legsInTransit(b.legsInTransit), b.aboard && t.blockers.aboard(b.aboard)].filter(Boolean) as string[] : [];
  return (
    <section aria-labelledby="cl-t" className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-5">
      <h2 id="cl-t" className="font-bold">{t.closeTitle}</h2>
      <p className="text-[13px] text-ink-muted">{t.closeHint}</p>
      {items.length > 0 && <ul className="list-disc ps-5 text-sm">{items.map((x) => <li key={x}>{x}</li>)}</ul>}
      {b?.liveSessions.length ? <p dir="ltr" className="text-sm text-ink-secondary">{b.liveSessions.map((s) => s.plate).join(' · ')}</p> : null}
      <Button loading={pending} onClick={press}>{t.closeBtn}</Button>
      {msg && <InlineAlert tone={msg.tone}>{msg.text}</InlineAlert>}
    </section>
  );
}

export function CloseView({ services, serviceId, ledger, canClose, canReconcile, attention, earlier = [] }: CloseViewProps) {
  const lang = useDashLang(); const t = CLOSE[lang]; const money = useMoney();
  const cash = ledger?.cash ?? null; const status = ledger?.day.status ?? '';
  return (
    <div className="space-y-6">
      <BackToShuttle lang={lang} serviceId={serviceId} />
      <h1 className="text-xl font-bold">{t.title}</h1>
      {serviceId && <EarlierOpenDays lang={lang} basePath="/dashboard/shuttle/close" serviceId={serviceId} dates={earlier} />}
      {services.length > 1 && (
        <nav aria-label={t.service}><ul className="flex flex-wrap gap-2">{services.map((s) => (
          <li key={s.id}><Link href={`/dashboard/shuttle/close?service=${s.id}`} aria-current={s.id === serviceId ? 'page' : undefined} className={buttonClass(s.id === serviceId ? 'primary' : 'secondary', 'md', false)}>{s.name}</Link></li>
        ))}</ul></nav>
      )}
      {!ledger ? <p className="text-ink-secondary">{t.noDay}</p> : (
        <>
          <p className="text-sm text-ink-secondary"><span dir="ltr">{ledger.day.serviceDate}</span> · {t.status[status] ?? status}</p>
          {attention && (
            <section aria-labelledby="at-t" className="space-y-1 rounded-2xl border border-line-default bg-surface-card p-5">
              <h2 id="at-t" className="font-bold">{t.attentionTitle}</h2>
              {(() => { const a = [attention.halted && t.attention.halted(attention.halted), attention.overdueLegs && t.attention.overdueLegs(attention.overdueLegs), attention.requestsWaiting && t.attention.requestsWaiting(attention.requestsWaiting), cash && cash.totals.unpaidBookings > 0 && t.unpaidBookings + ': ' + cash.totals.unpaidBookings].filter(Boolean) as string[];
                return a.length === 0 ? <p className="text-sm text-ink-secondary">{t.attentionNone}</p> : <ul className="list-disc ps-5 text-sm">{a.map((x) => <li key={x}>{x}</li>)}</ul>; })()}
            </section>
          )}
          {cash && (
            <dl className="grid gap-3 sm:grid-cols-4">
              {([['due', cash.totals.due], ['collected', cash.totals.collected], ['outstanding', cash.totals.outstanding]] as const).map(([k, v]) => (
                <div key={k} className="rounded-2xl border border-line-default bg-surface-card p-4"><dt className="text-[13px] text-ink-muted">{t[k]}</dt><dd className="text-lg font-bold">{money(v)}</dd></div>
              ))}
              <div className="rounded-2xl border border-line-default bg-surface-card p-4"><dt className="text-[13px] text-ink-muted">{t.unpaidBookings}</dt><dd dir="ltr" className="text-lg font-bold">{cash.totals.unpaidBookings}</dd></div>
            </dl>
          )}
          {status === 'open' && canClose && <CloseBox ledger={ledger} />}
          {status === 'closed' && (cash ? (canReconcile ? <ReconcileForm dayId={ledger.day.id} expected={cash.expected} /> : null) : <p className="text-sm text-ink-secondary">{t.noCash}</p>)}
          {status === 'reconciled' && cash?.reconciliation && <Reconciled r={cash.reconciliation} />}
        </>
      )}
    </div>
  );
}
