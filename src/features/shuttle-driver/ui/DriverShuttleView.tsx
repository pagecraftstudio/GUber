'use client';
import Link from 'next/link';
import { useState, useTransition } from 'react';
import { formatNumber, type Lang } from '@/ds/format';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { buttonClass } from '@/ds/primitives/button-class';
import { QrScanner } from '@/features/driver/QrScanner';
import { newKey } from '@/features/shuttle-customer/ui/useShuttleAction';
import type { SessionState } from '@/features/shuttle/types';
import { alightAction, arriveAction, boardTicketAction, boardWalkInAction, addWalkInAction, closeLoadingAction, departAction, identityAction, openLoadingAction, type DriverResult } from '../actions';
import type { BoardAnswer, DriverSession, IdentityCard, Manifest } from '../types';
import { DriverCashCard } from '@/features/shuttle-cash/ui/DriverCashCard';
import type { DriverCash } from '@/features/shuttle-cash/types';
import { DST, driverShuttleError } from './text';

type Props = { lang: Lang; sessions: DriverSession[]; manifest: Manifest | null; cash?: DriverCash | null };
const Say = ({ tone, children }: { tone: 'success' | 'warning' | 'error' | 'info'; children: React.ReactNode }) => <InlineAlert tone={tone}>{children}</InlineAlert>;

/** One transient message line shared by the controls of the screen; a refusal and a business answer both end up here, in the driver's language. */
function useSay(lang: Lang) {
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<{ tone: 'success' | 'warning' | 'error' | 'info'; text: string } | null>(null);
  const call = <T,>(work: () => Promise<DriverResult<T>>, ok: (v: T) => { tone: 'success' | 'warning' | 'info'; text: string } | null) => {
    setMsg(null);
    start(async () => {
      const r = await work();
      setMsg(r.ok ? ok(r.value) : { tone: 'error', text: driverShuttleError(lang, r.code, r.detail) });
    });
  };
  return { pending, msg, setMsg, call };
}

export function DriverShuttleView({ lang, sessions, manifest, cash = null }: Props) {
  const t = DST[lang];
  const n = (v: number) => formatNumber(v, lang);
  if (sessions.length === 0) return <section className="space-y-2 py-10 text-center"><h1 className="text-xl font-bold">{t.none}</h1><p className="text-ink-secondary">{t.noneBody}</p></section>;
  const cur = manifest ? sessions.find((s) => s.sessionId === manifest.session.id) ?? sessions[0]! : sessions[0]!;
  return (
    <div className="space-y-4">
      {sessions.length > 1 && (
        <nav aria-label={t.pick}>
          <ul className="flex flex-wrap gap-2">{sessions.map((s) => (
            <li key={s.sessionId}><Link href={`/driver/shuttle?s=${s.sessionId}`} aria-current={s.sessionId === cur.sessionId ? 'page' : undefined}
              className={buttonClass(s.sessionId === cur.sessionId ? 'primary' : 'secondary', 'md', false)}>{s.busLabel}</Link></li>))}
          </ul>
        </nav>
      )}
      {manifest ? <Session key={cur.sessionId} lang={lang} s={cur} m={manifest} n={n} cash={cash} /> : <Say tone="warning">{t.errors.not_found}</Say>}
    </div>
  );
}

function Session({ lang, s, m, n, cash }: { lang: Lang; s: DriverSession; m: Manifest; n: (v: number) => string; cash: DriverCash | null }) {
  const t = DST[lang];
  const st: SessionState = m.session.state;
  const { pending, msg, call } = useSay(lang);
  const act = { sessionId: s.sessionId, expectedState: st };
  const press = (fn: typeof departAction) => call(() => fn({ ...act, key: newKey() }), () => null);
  const due = m.aboard.filter((a) => a.dueHere);
  return (
    <div className="space-y-4">
      <header className="space-y-1 rounded-2xl border border-line-default bg-surface-card p-4">
        <h1 className="text-xl font-bold">{s.busLabel} · {t.state[st] ?? st}</h1>
        <p className="text-sm text-ink-secondary">{s.serviceName}{m.session.stationName ? ` · ${t.station}: ${m.session.stationName}` : ''}</p>
        <p className="text-sm font-medium">{t.aboard(n(m.aboardCount), n(m.session.capacity))}</p>
      </header>
      {msg && <Say tone={msg.tone}>{msg.text}</Say>}

      <div className="flex flex-wrap gap-2">
        {st === 'ready' && <Button loading={pending} onClick={() => press(openLoadingAction)}>{t.openLoading}</Button>}
        {st === 'loading' && <Button variant="secondary" loading={pending} onClick={() => press(closeLoadingAction)}>{t.closeLoading}</Button>}
        {st === 'loading' && <Button loading={pending} onClick={() => press(departAction)}>{t.depart}</Button>}
        {st === 'in_transit' && <Button loading={pending} onClick={() => press(arriveAction)}>{t.arrive}</Button>}
        {st === 'arrived' && <Button loading={pending} onClick={() => press(openLoadingAction)}>{m.session.isLastStation ? t.reverseAtEnd : t.startLoading}</Button>}
      </div>

      {st === 'arrived' && (
        <section aria-labelledby="due-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-4">
          <h2 id="due-t" className="font-bold">{t.dueTitle}</h2>
          {due.length === 0 ? <p className="text-sm text-ink-secondary">{t.dueNone}</p> : (
            <>
              <ul className="text-sm">{due.map((a) => <li key={a.boardingId}>{a.name} · {t.ticketOf(n(a.ticketIndex))}</li>)}</ul>
              <Button loading={pending} onClick={() => call(() => alightAction({ sessionId: s.sessionId, key: newKey() }),
                (v) => ({ tone: 'success', text: v.outcome === 'alighted' ? `${t.alighted(n(v.alighted))} ${v.completedBookings > 0 ? t.completed(n(v.completedBookings)) : ''}`.trim() : t.nothingToAlight }))}>{t.dropDue(n(due.length))}</Button>
            </>
          )}
        </section>
      )}

      {st === 'loading' && <Boarding lang={lang} s={s} m={m} n={n} call={call} pending={pending} />}

      {cash && <DriverCashCard lang={lang} cash={cash} />}

      <section aria-labelledby="ab-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-4">
        <h2 id="ab-t" className="font-bold">{t.aboardTitle}</h2>
        {m.aboard.length === 0 ? <p className="text-sm text-ink-secondary">{t.none2}</p> : (
          <ul className="space-y-1 text-sm">{m.aboard.map((a) => <li key={a.boardingId}>{a.name} · {a.fromName} → {a.toName}{a.dueHere ? ' ●' : ''}</li>)}</ul>
        )}
      </section>
    </div>
  );
}

type Call = ReturnType<typeof useSay>['call'];
function Boarding({ lang, s, m, n, call, pending }: { lang: Lang; s: DriverSession; m: Manifest; n: (v: number) => string; call: Call; pending: boolean }) {
  const t = DST[lang];
  const [code, setCode] = useState('');
  const [camera, setCamera] = useState(false);
  const [card, setCard] = useState<IdentityCard | null>(null);
  const [toPos, setToPos] = useState('');
  const [seats, setSeats] = useState('1');

  const boardWith = (text: string) => call(() => boardTicketAction({ sessionId: s.sessionId, code: text, key: newKey() }), (v) => { setCard(null); return boardText(v); });
  const boardText = (v: BoardAnswer) => v.outcome === 'boarded'
    ? { tone: 'success' as const, text: `${t.boardedOk(v.passenger ?? '')}${v.complete ? ` ${t.fullBooking}` : ''}` }
    : { tone: 'warning' as const, text: `${t.outcome[v.outcome]}${v.outcome === 'wrong_station' && v.expectedName ? ` ${t.expectedAt(v.expectedName)}` : ''}` };
  const walkIn = () => call(async () => {
    const w = await addWalkInAction({ sessionId: s.sessionId, toPos: Number(toPos), seats: Number(seats), key: newKey() });
    if (!w.ok || w.value.outcome === 'no_capacity') return w.ok ? ({ ok: false, code: 'business_rule', detail: 'shuttle_full' } as const) : w;
    return boardWalkInAction({ sessionId: s.sessionId, bookingId: w.value.bookingId, key: newKey() });
  }, boardText);

  return (
    <>
      <section aria-labelledby="bd-t" className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-4">
        <h2 id="bd-t" className="font-bold">{t.boardTitle}</h2>
        <Button variant="secondary" onClick={() => setCamera((v) => !v)}>{camera ? t.stopScan : t.scan}</Button>
        <QrScanner active={camera} unavailableText={t.camera} onToken={(text) => { setCamera(false); setCode(text); boardWith(text); }} />
        <label className="block text-sm font-medium" htmlFor="code">{t.code}</label>
        <input id="code" dir="ltr" value={code} onChange={(e) => setCode(e.target.value)} maxLength={200} autoComplete="off" className="w-full rounded-xl border border-line-default bg-surface-card p-3" />
        <p className="text-[13px] text-ink-muted">{t.codeHint}</p>
        <div className="flex flex-wrap gap-2">
          <Button loading={pending} disabled={code.trim() === ''} onClick={() => boardWith(code.trim())}>{t.board}</Button>
          <Button variant="secondary" loading={pending} disabled={code.trim() === ''} onClick={() => call(() => identityAction({ sessionId: s.sessionId, code: code.trim() }), (v) => { setCard(v); return null; })}>{t.checkId}</Button>
        </div>
        {card && (
          <div className="rounded-xl border border-line-default p-3 text-sm">
            <p className="font-medium">{t.verdict[card.verdict] ?? t.verdict.unknown}</p>
            {card.student && <p>{t.student}: {card.student.name ?? '—'} · {t.masarId}: <span dir="ltr">{card.student.masarId}</span> · {card.verified ? t.verifiedQr : t.unverified}</p>}
            {card.booking && <p>{card.booking.fromName} → {card.booking.toName} · {t.seatsOf(n(card.booking.boardedSeats), n(card.booking.seats))}</p>}
          </div>
        )}
      </section>

      <section aria-labelledby="wi-t" className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-4">
        <h2 id="wi-t" className="font-bold">{t.walkTitle}</h2>
        <label className="block text-sm font-medium" htmlFor="wto">{t.walkTo}</label>
        <select id="wto" value={toPos} onChange={(e) => setToPos(e.target.value)} className="w-full rounded-xl border border-line-default bg-surface-card p-3">
          <option value="" />
          {m.freeAhead.filter((f) => f.free > 0).map((f) => <option key={f.toPos} value={f.toPos}>{f.toName}</option>)}
        </select>
        <label className="block text-sm font-medium" htmlFor="wse">{t.walkSeats}</label>
        <input id="wse" type="number" inputMode="numeric" min={1} max={20} dir="ltr" value={seats} onChange={(e) => setSeats(e.target.value)} className="w-24 rounded-xl border border-line-default bg-surface-card p-3" />
        <div><Button loading={pending} disabled={toPos === '' || !(Number(seats) >= 1)} onClick={walkIn}>{t.walkAdd}</Button></div>
      </section>

      <section aria-labelledby="hr-t" className="space-y-2 rounded-2xl border border-line-default bg-surface-card p-4">
        <h2 id="hr-t" className="font-bold">{t.hereTitle}</h2>
        {m.boardingHere.length === 0 ? <p className="text-sm text-ink-secondary">{t.none2}</p> : (
          <ul className="space-y-1 text-sm">{m.boardingHere.map((b) => <li key={b.bookingId}>{b.name} → {b.toName} · {t.seatsOf(n(b.boardedSeats), n(b.seats))}</li>)}</ul>
        )}
      </section>
    </>
  );
}
