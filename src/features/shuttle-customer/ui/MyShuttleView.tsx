'use client';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useRef, useState } from 'react';
import { formatDateTime } from '@/ds/format';
import { Button } from '@/ds/primitives/Button';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { TicketQrImage } from '@/ui/components/public/TicketQrImage';
import { cancelShuttleBookingAction, shuttleTicketsAction } from '../actions';
import type { MyShuttleBooking, ShuttleTicket } from '../types';
import { CT } from './text';
import { newKey, useShuttleAction } from './useShuttleAction';

const WAIT_REFRESH_MS = 10_000;
const Err = ({ text }: { text: string | null }) => (text ? <p role="alert" className="mt-2 text-sm font-medium text-status-error-fg">{text}</p> : null);

/** While something is waiting for the company, re-read the list so a confirmation shows up without a manual refresh. */
function useWaitingRefresh(waiting: boolean) {
  const router = useRouter();
  useEffect(() => {
    if (!waiting) return;
    const id = window.setInterval(() => { if (document.visibilityState === 'visible' && navigator.onLine) router.refresh(); }, WAIT_REFRESH_MS);
    return () => window.clearInterval(id);
  }, [waiting, router]);
}

function Tickets({ lang, bookingId }: { lang: 'en' | 'ar'; bookingId: string }) {
  const t = CT[lang];
  const [list, setList] = useState<ShuttleTicket[] | null>(null);
  const act = useShuttleAction(lang);
  const open = () => act.run(() => shuttleTicketsAction(bookingId), setList);
  if (!list) return (<div><Button variant="secondary" loading={act.pending} onClick={open}>{act.pending ? t.loading : t.showTickets}</Button><Err text={act.error} /></div>);
  return (
    <div className="space-y-3">
      <ul className="grid gap-4 sm:grid-cols-2">
        {list.map((k) => (
          <li key={k.ticketId} className="flex flex-col items-center gap-2 rounded-xl border border-line-default p-3">
            <p className="text-sm font-medium">{t.ticketN(k.index)}</p>
            {k.payload ? <TicketQrImage payload={k.payload} label={`${t.qrAlt} · ${t.ticketN(k.index)}`} /> : <p className="py-6 text-sm text-ink-muted">{t.boardedTicket}</p>}
          </li>
        ))}
      </ul>
      <p className="text-[13px] text-ink-muted">{t.qrHint}</p>
      <Button variant="secondary" onClick={() => setList(null)}>{t.hideTickets}</Button>
    </div>
  );
}

function BookingCard({ lang, b }: { lang: 'en' | 'ar'; b: MyShuttleBooking }) {
  const t = CT[lang];
  const act = useShuttleAction(lang);
  const key = useRef(newKey());
  const [note, setNote] = useState<string | null>(null);
  const live = b.status === 'requested' || b.status === 'confirmed';
  const cancel = () => act.run(() => cancelShuttleBookingAction({ bookingId: b.bookingId, key: key.current }), (r) => { setNote(r.outcome === 'cancelled' ? t.cancelled : t.alreadyProcessed); key.current = newKey(); });
  return (
    <li className={`space-y-3 rounded-2xl border border-line-default bg-surface-card p-5 ${live || b.status === 'boarded' ? '' : 'opacity-80'}`}>
      <div className="flex flex-wrap items-start justify-between gap-2">
        <p className="font-bold">{t.tripLine(b.fromName, b.toName)}</p>
        <p className="rounded-full border border-line-default px-3 py-0.5 text-sm font-medium">{t.status[b.status] ?? b.status}</p>
      </div>
      <p className="text-sm text-ink-secondary">{b.serviceName} · {b.serviceDate} · {t.bus(b.runNo)} · {t.seatsOf(b.seats)}</p>
      <p className="text-[13px] text-ink-muted">{formatDateTime(b.requestedAt, lang)}</p>
      {b.status === 'requested' && <InlineAlert tone="warning">{t.notSeat}</InlineAlert>}
      {b.status === 'confirmed' && <Tickets lang={lang} bookingId={b.bookingId} />}
      {note && <p role="status" className="text-sm font-medium">{note}</p>}
      {live && <Button variant="secondary" loading={act.pending} onClick={cancel}>{act.pending ? t.cancelling : b.status === 'requested' ? t.cancel : t.cancelConfirmed}</Button>}
      <Err text={act.error} />
    </li>
  );
}

export function MyShuttleView({ lang, bookings, serviceHref }: { lang: 'en' | 'ar'; bookings: MyShuttleBooking[]; serviceHref: string | null }) {
  const t = CT[lang];
  useWaitingRefresh(bookings.some((b) => b.status === 'requested'));
  return (
    <div className="space-y-4">
      <h1 className="text-xl font-bold">{t.listTitle}</h1>
      <p className="text-sm text-ink-secondary">{t.listIntro}</p>
      {serviceHref && <Link href={serviceHref} className={buttonClass('primary', 'md', true)}>{t.askAgain}</Link>}
      {bookings.length === 0 ? <p className="text-ink-secondary">{t.none}</p> : <ul className="space-y-4">{bookings.map((b) => <BookingCard key={b.bookingId} lang={lang} b={b} />)}</ul>}
      {bookings.some((b) => b.status === 'requested') && <p className="text-[13px] text-ink-muted">{t.refreshes}</p>}
    </div>
  );
}
