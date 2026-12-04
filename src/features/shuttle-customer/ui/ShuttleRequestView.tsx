'use client';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useMemo, useRef, useState } from 'react';
import { useCaptchaGate } from '@/components/captcha/useCaptchaGate';
import { track } from '@/lib/analytics/events';
import { normalizeDigits } from '@/ds/format/normalize-digits';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { buttonClass } from '@/ds/primitives/button-class';
import { controlClass } from '@/ds/primitives/Input';
import { requestShuttleAction } from '../actions';
import type { Availability, MyShuttleBooking, ShuttleProfile } from '../types';
import { CT } from './text';
import { newKey, useShuttleAction } from './useShuttleAction';

const REFRESH_MS = 15_000;
const Err = ({ text }: { text: string | null }) => (text ? <p role="alert" className="mt-1 text-sm font-medium text-status-error-fg">{text}</p> : null);

/** Seat counts move while the page is open: re-read them quietly while the tab is visible. Only the numbers change; what the customer picked stays. */
function useQuietRefresh() {
  const router = useRouter();
  useEffect(() => {
    const id = window.setInterval(() => { if (document.visibilityState === 'visible' && navigator.onLine) router.refresh(); }, REFRESH_MS);
    return () => window.clearInterval(id);
  }, [router]);
}

export function ShuttleRequestView({ lang, availability, profile }: { lang: 'en' | 'ar'; availability: Availability; profile: ShuttleProfile }) {
  const t = CT[lang];
  useQuietRefresh();
  const open = useMemo(() => availability.runs.filter((r) => r.accepting && r.stations.some((s) => s.canBoard)), [availability.runs]);
  const [runId, setRunId] = useState('');
  const [fromPos, setFromPos] = useState('');
  const [toPos, setToPos] = useState('');
  const [seats, setSeats] = useState('1');
  const [fullName, setFullName] = useState(profile.fullName);
  const [phone, setPhone] = useState(profile.phone ?? '');
  const [sent, setSent] = useState<MyShuttleBooking | null>(null);
  const attempt = useRef<{ sig: string; key: string } | null>(null);
  const gate = useCaptchaGate('booking', lang);
  const act = useShuttleAction(lang);

  const shown = open.length > 0 && !sent;
  useEffect(() => { if (shown) track(lang, 'shuttle_view'); }, [shown, lang]); // fires when the form appears (again only if every bus closed and one reopened)

  const run = open.find((r) => r.runId === runId) ?? open[0] ?? null; // a bus that stopped taking requests silently falls back to the first open one
  const boardable = run?.stations.filter((s) => s.canBoard) ?? [];
  const from = Number(fromPos);
  const fromOk = fromPos !== '' && boardable.some((s) => s.pos === from);
  const dests = run && fromOk ? run.stations.filter((s) => s.pos > from) : [];
  const to = Number(toPos);
  const toOk = toPos !== '' && dests.some((s) => s.pos === to);
  const span = run && fromOk && toOk ? run.stations.filter((s) => s.pos >= from && s.pos < to) : [];
  const freeOnSpan = span.length ? Math.min(...span.map((s) => s.freeAfter ?? 0)) : null;
  const maxSeats = Math.max(1, Math.min(availability.day?.maxSeatsPerRequest ?? 4, freeOnSpan ?? 20));
  const seatsN = Number(normalizeDigits(seats));
  const seatsOk = Number.isInteger(seatsN) && seatsN >= 1 && seatsN <= maxSeats;
  const canSend = Boolean(run) && fromOk && toOk && seatsOk && fullName.trim().length >= 2 && phone.trim().length >= 5 && gate.ready && !act.pending;

  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!run || !canSend) return;
    const input = { runId: run.runId, fromPos: from, toPos: to, seats: seatsN, fullName: fullName.trim(), phone: normalizeDigits(phone.trim()) };
    track(lang, 'shuttle_request_submit');
    const sig = JSON.stringify(input);
    if (attempt.current?.sig !== sig) attempt.current = { sig, key: newKey() };
    act.run(() => requestShuttleAction({ ...input, key: attempt.current!.key }, gate.token), (b) => { setSent(b); attempt.current = null; track(lang, 'shuttle_request_sent'); }, () => gate.spent());
  };

  if (sent) {
    return (
      <div className="space-y-4">
        <InlineAlert tone="success" title={t.sentTitle}>{t.sentText}</InlineAlert>
        <p className="text-sm">{t.tripLine(sent.fromName, sent.toName)} · {t.seatsOf(sent.seats)}</p>
        <Link href="/my-bookings/shuttle" className={buttonClass('primary', 'md', true)}>{t.trackIt}</Link>
      </div>
    );
  }
  if (!availability.day) return <p className="text-ink-secondary">{t.noDay}</p>;
  if (open.length === 0) return <p className="text-ink-secondary">{t.noBus}</p>;
  return (
    <form onSubmit={submit} className="space-y-4" noValidate>
      <p className="text-sm text-ink-secondary">{t.intro}</p>
      <label className="block text-sm font-medium">{t.pickBus}
        <select value={run?.runId ?? ''} onChange={(e) => { setRunId(e.target.value); setFromPos(''); setToPos(''); }} className={`${controlClass(false)} mt-1`}>
          {open.map((r) => <option key={r.runId} value={r.runId}>{t.bus(r.runNo)} · {t.nowAt(r.currentName)}</option>)}
        </select>
      </label>
      <label className="block text-sm font-medium">{t.from}
        <select value={fromPos} onChange={(e) => { setFromPos(e.target.value); setToPos(''); }} className={`${controlClass(false)} mt-1`}>
          <option value="">{t.pickFrom}</option>
          {boardable.map((s) => <option key={s.pos} value={s.pos}>{s.name}</option>)}
        </select>
      </label>
      <label className="block text-sm font-medium">{t.to}
        <select value={toPos} disabled={!fromOk} onChange={(e) => setToPos(e.target.value)} className={`${controlClass(false)} mt-1`}>
          <option value="">{t.pickTo}</option>
          {dests.map((s) => <option key={s.pos} value={s.pos}>{s.name}</option>)}
        </select>
      </label>
      <label className="block text-sm font-medium">{t.seats}{freeOnSpan !== null && <span className="ms-2 font-normal text-ink-muted">({t.free(freeOnSpan)})</span>}
        <input dir="ltr" inputMode="numeric" value={seats} onChange={(e) => setSeats(e.target.value)} aria-invalid={!seatsOk} className={`${controlClass(!seatsOk)} mt-1`} />
      </label>
      <label className="block text-sm font-medium">{t.fullName}
        <input value={fullName} autoComplete="name" onChange={(e) => setFullName(e.target.value)} className={`${controlClass(false)} mt-1`} />
      </label>
      <label className="block text-sm font-medium">{t.phone}
        <input dir="ltr" type="tel" inputMode="tel" autoComplete="tel" value={phone} onChange={(e) => setPhone(e.target.value)} className={`${controlClass(false)} mt-1`} />
        <span className="mt-1 block text-[13px] font-normal text-ink-muted">{t.phoneHint}</span>
      </label>
      {gate.widget}
      <Err text={act.error} />
      <Button type="submit" fullWidth loading={act.pending} disabled={!canSend}>{act.pending ? t.sending : t.send}</Button>
      <p className="text-[13px] text-ink-muted">{t.ttl(availability.day.requestTtlMinutes)}</p>
    </form>
  );
}
