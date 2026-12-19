'use client';

import { pillClass } from '@/ds/primitives/button-class';
import { ArrowLeft, ArrowRight, RefreshCw, WifiOff } from 'lucide-react';
import Link from 'next/link';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { StatusBadge } from '@/ds/data/StatusBadge';
import { ConfirmDialog } from '@/ds/feedback/Dialog';
import { EmptyState, ErrorState, Skeleton, SkeletonRegion } from '@/ds/feedback/States';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import type { Lang } from '@/ds/format';
import { Identifier } from '@/ds/format/Identifier';
import { Button, IconButton } from '@/ds/primitives/Button';
import { cx, FOCUS } from '@/ds/primitives/cx';
import { getSupabaseBrowser } from '@/ui/lib/real/supabaseBrowser';
import { arBoardMessages, DRIVER_TEXT } from './driver-text';
import { DRIVER_SCREENS_TEXT } from './driver-screens-text';
import { BOARD_MESSAGES, BoardError, createDriverApi, type DriverTrip } from './driverApi';
import { createDriverScreensApi, ScreenError, type BagAction, type EndTripResult, type ManifestBag, type ManifestPassenger, type ScreenErrorCode } from './driverScreensApi';
import { browserStore, clearManifest, loadManifest, saveManifest } from './manifest-cache';
import { isOpenTrip } from './trip-groups';

function BagCard({ b, lang, busy, onMark }: { b: ManifestBag; lang: Lang; busy: boolean; onMark: (a: BagAction) => void }) {
  const x = DRIVER_SCREENS_TEXT[lang].manifest;
  const t = x.bags;
  const done = b.status === 'delivered';
  const party = (label: string, name: string, phone: string | null) => (
    <p className="text-[13px] text-ink-secondary">{label}: <bdi className="text-ink-primary">{name}</bdi>
      {phone ? <> · <a href={`tel:${phone}`} className="underline" aria-label={`${t.call} ${name}`}><bdi dir="ltr" className="tabular-nums">{phone}</bdi></a></> : null}</p>
  );
  return (
    <li className="space-y-1 border-b border-line-default py-3" data-testid="bag-row">
      <div className="flex items-start justify-between gap-3">
        <p className="text-base font-medium text-ink-primary">{t.bagCount(b.bags_count, lang)}</p>
        <span className="text-[13px] text-ink-secondary">{done ? t.done : b.picked_up_at ? t.pickedUp : null}</span>
      </div>
      {party(t.sender, b.sender_name, b.sender_phone)}
      {party(t.receiver, b.receiver_name, b.receiver_phone)}
      {b.pickup_stop || b.dropoff_stop ? (
        <p className="text-[13px] text-ink-secondary">
          {b.pickup_stop ? <>{x.pickup}: <bdi>{b.pickup_stop}</bdi></> : null}{b.pickup_stop && b.dropoff_stop ? ' · ' : null}{b.dropoff_stop ? <>{x.dropoff}: <bdi>{b.dropoff_stop}</bdi></> : null}
        </p>
      ) : null}
      <p className="text-[13px] text-ink-muted">{x.reference}: <Identifier value={b.reference} /></p>
      {!done ? (
        <Button variant={b.picked_up_at ? 'primary' : 'secondary'} size="lg" fullWidth disabled={busy} onClick={() => onMark(b.picked_up_at ? 'delivered' : 'picked_up')} data-testid="bag-mark">
          {b.picked_up_at ? t.delivered : t.took}
        </Button>
      ) : null}
    </li>
  );
}

const boardingOf = (p: ManifestPassenger): 'not_boarded' | 'partial' | 'boarded' => (p.seats_boarded <= 0 ? 'not_boarded' : p.seats_boarded >= p.seats ? 'boarded' : 'partial');

function Passenger({ p, lang }: { p: ManifestPassenger; lang: Lang }) {
  const x = DRIVER_SCREENS_TEXT[lang].manifest;
  const seats = DRIVER_TEXT[lang].seats(p.seats, lang);
  return (
    <li className="space-y-1 border-b border-line-default py-3">
      <div className="flex items-start justify-between gap-3">
        <p className="min-w-0 text-base font-medium break-words text-ink-primary">{p.passenger_name}</p>
        <StatusBadge domain="boarding" value={boardingOf(p)} />
      </div>
      <p className="text-sm text-ink-secondary tabular-nums">
        {seats}{p.seats > 1 || p.seats_boarded > 0 ? ` · ${x.boardedOfSeats(p.seats_boarded, p.seats, lang)}` : ''}
        {p.is_subscriber ? <span className="ms-2 rounded-ds-md border border-line-default px-1.5 py-0.5 text-[12px] text-ink-primary">{x.subscriber}</span> : null}
      </p>
      {p.pickup_stop || p.dropoff_stop ? (
        <p className="text-[13px] text-ink-secondary">
          {p.pickup_stop ? <>{x.pickup}: <bdi>{p.pickup_stop}</bdi></> : null}
          {p.pickup_stop && p.dropoff_stop ? ' · ' : null}
          {p.dropoff_stop ? <>{x.dropoff}: <bdi>{p.dropoff_stop}</bdi></> : null}
        </p>
      ) : null}
      <p className="text-[13px] text-ink-muted">{x.reference}: <Identifier value={p.reference} /></p>
    </li>
  );
}

/**
 * Trip manifest + End trip. Everything the driver sees comes from two reads (their own assigned trips, and the manifest RPC, which refuses a trip that is not theirs);
 * ending is ONE call to driver_end_trip. The button mirrors the server rules (open status, after departure) only to save a pointless tap: the database decides.
 * The manifest carries no phone, email, price or payment (migration 0060).
 */
export function DriverTripManifest({ tripId, lang = 'ar' }: { tripId: string; lang?: Lang }) {
  const x = DRIVER_SCREENS_TEXT[lang];
  const m = x.manifest;
  const client = useMemo(() => getSupabaseBrowser(), []);
  const trips = useMemo(() => createDriverApi(client), [client]);
  const screens = useMemo(() => createDriverScreensApi(client), [client]);

  const [trip, setTrip] = useState<DriverTrip | null>(null);
  const [rows, setRows] = useState<ManifestPassenger[] | null>(null);
  const [bags, setBags] = useState<ManifestBag[]>([]);
  const [bagBusy, setBagBusy] = useState(false);
  const [bagError, setBagError] = useState<string | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [confirming, setConfirming] = useState(false);
  const [endError, setEndError] = useState<string | null>(null);
  const [done, setDone] = useState<EndTripResult | null>(null);
  /** set only when the list on screen is the saved copy (the network was unreachable): read-only, nothing can be ended from it */
  const [offlineCopy, setOfflineCopy] = useState<string | null>(null);

  // the signed-in user id from the local session (no network). Without one nothing is cached or read from the cache.
  const userId = useCallback(async (): Promise<string | null> => {
    try { return (await client.auth.getSession()).data.session?.user.id ?? null; } catch { return null; }
  }, [client]);

  const load = useCallback(() => {
    setLoadError(null);
    // the trip header is optional: a finished trip is no longer in the "my trips" list, the manifest still opens
    const header = trips.myTrips().then((all) => all.find((t) => t.trip_id === tripId) ?? null).catch((e) => {
      if (e instanceof BoardError && e.code === 'not_signed_in') throw e;
      return null;
    });
    // bags are best effort: a failure here never hides the passenger list (an older database has no bag RPC)
    const bagList = screens.bags(tripId).catch(() => [] as ManifestBag[]);
    Promise.all([header, screens.manifest(tripId), bagList])
      .then(async ([t, list, bagRows]) => {
        setTrip(t); setRows(list); setBags(bagRows); setOfflineCopy(null);
        const uid = await userId();
        // a finished trip is wiped, an open one is kept for the next time the signal drops; an unknown header (not in my open list) is not cached
        if (t && uid && isOpenTrip(t.status)) saveManifest(browserStore(), { tripId, userId: uid, rows: list, trip: { origin_name: t.origin_name, destination_name: t.destination_name, departure_at: t.departure_at, arrival_at: t.arrival_at, status: t.status } });
        else if (t) clearManifest(browserStore());
      })
      .catch(async (e) => {
        if (e instanceof ScreenError && e.code === 'network') {
          const uid = await userId();
          const copy = uid ? loadManifest(browserStore(), tripId, uid) : null;
          if (copy) {
            setTrip(copy.trip ? { trip_id: tripId, company_name: '', ...copy.trip, expected: 0, boarded: 0, remaining: 0 } : null);
            setRows(copy.rows); setOfflineCopy(copy.savedAt);
            return;
          }
        }
        if (e instanceof ScreenError) setLoadError(x.errors[e.code]);
        else if (e instanceof BoardError) setLoadError((lang === 'ar' ? arBoardMessages : BOARD_MESSAGES)[e.code]);
        else setLoadError(x.errors.unknown);
      });
  }, [trips, screens, tripId, x.errors, lang, userId]);
  useEffect(() => { load(); }, [load]);

  const endTrip = async () => {
    setEndError(null);
    try {
      const r = await screens.endTrip(tripId);
      setDone(r);
      clearManifest(browserStore());   // the trip is over: its passenger list does not stay on the phone
      setTrip((cur) => (cur ? { ...cur, status: 'completed' } : cur));
    } catch (e) {
      const code: ScreenErrorCode = e instanceof ScreenError ? e.code : 'unknown';
      setEndError(x.errors[code]);
    } finally { setConfirming(false); }
  };

  const markBag = async (id: string, action: BagAction) => {
    setBagError(null); setBagBusy(true);
    try {
      await screens.markBags(tripId, id, action);
      setBags(await screens.bags(tripId));
    } catch (e) {
      setBagError(x.errors[e instanceof ScreenError ? e.code : 'unknown']);
    } finally { setBagBusy(false); }
  };

  const back = (
    <Link href="/driver" className={pillClass()}>
      <ArrowLeft size={16} strokeWidth={1.5} aria-hidden="true" className="rtl:rotate-180" />{m.back}
    </Link>
  );

  if (loadError) return <div className="space-y-4">{back}<ErrorState title={m.loadErrorTitle} description={loadError} onRetry={load} retryLabel={m.retry} /></div>;
  if (!rows) return <div className="space-y-4">{back}<SkeletonRegion label={m.loading}><div className="space-y-2">{[0, 1, 2].map((i) => <div key={i} className="space-y-2 border-b border-line-default py-3"><Skeleton className="h-5 w-2/3" /><Skeleton className="h-4 w-1/2" /></div>)}</div></SkeletonRegion></div>;

  const open = trip ? isOpenTrip(trip.status) : false;
  const started = trip ? Date.now() >= new Date(trip.departure_at).getTime() : false;
  const canEnd = open && started && !done && !offlineCopy;
  const expected = rows.reduce((n, r) => n + r.seats, 0);
  const boarded = rows.reduce((n, r) => n + r.seats_boarded, 0);
  const remaining = Math.max(0, expected - boarded);

  return (
    <div className="space-y-5">
      {back}
      <header className="space-y-2">
        {trip ? (
          <>
            <div className="flex items-start justify-between gap-3">
              <h1 className="flex min-w-0 flex-wrap items-center gap-x-2 text-2xl font-medium text-ink-primary">
                <bdi>{trip.origin_name}</bdi><ArrowRight size={20} strokeWidth={1.5} aria-hidden="true" className="shrink-0 rtl:rotate-180" /><bdi>{trip.destination_name}</bdi>
              </h1>
              <StatusBadge domain="trip" value={trip.status} />
            </div>
            <p className="text-sm text-ink-secondary tabular-nums">{x.today.window(trip.departure_at, trip.arrival_at, lang)}</p>
          </>
        ) : <h1 className="text-2xl font-medium text-ink-primary">{m.tripLabel}</h1>}
        <p className="text-sm text-ink-secondary tabular-nums" data-testid="manifest-summary">{m.summary(boarded, expected, lang)}</p>
      </header>

      {offlineCopy ? <InlineAlert tone="warning" title={m.offlineCopyTitle} action={<WifiOff size={18} strokeWidth={1.5} aria-hidden="true" />}>{m.offlineCopyBody(offlineCopy, lang)}</InlineAlert> : null}
      {done ? (
        <InlineAlert tone="info" title={m.doneTitle}>{done.changed ? m.doneBody(done.ended_at, done.boarded, done.expected, lang) : m.doneAlready}</InlineAlert>
      ) : null}
      {endError ? <InlineAlert tone="error">{endError}</InlineAlert> : null}

      {open && !done ? (
        <div className="space-y-2">
          <Link href={`/driver/boarding?trip=${encodeURIComponent(tripId)}`}
            className={cx('flex min-h-14 w-full items-center justify-center rounded-ds-md bg-action px-4 text-base font-medium text-on-action', FOCUS)}>{m.scan}</Link>
          <Button variant="secondary" size="lg" fullWidth disabled={!canEnd} onClick={() => setConfirming(true)} data-testid="end-trip">{m.endTrip}</Button>
          {offlineCopy ? <p className="text-[13px] text-ink-secondary">{m.offlineEnd}</p> : !started ? <p className="text-[13px] text-ink-secondary">{m.endBeforeDeparture}</p> : null}
        </div>
      ) : null}

      <section aria-labelledby="manifest-passengers" className="space-y-1">
        <div className="flex items-center justify-between gap-3">
          <h2 id="manifest-passengers" className="text-lg font-medium text-ink-primary">{m.passengers}</h2>
          <IconButton label={m.refresh} icon={<RefreshCw size={18} strokeWidth={1.5} />} onClick={load} />
        </div>
        {rows.length === 0 ? <EmptyState title={m.noPassengersTitle} description={m.noPassengersBody} /> : <ul>{rows.map((p) => <Passenger key={p.booking_id} p={p} lang={lang} />)}</ul>}
      </section>

      {bags.length > 0 ? (
        <section aria-labelledby="manifest-bags" className="space-y-1">
          <h2 id="manifest-bags" className="text-lg font-medium text-ink-primary">{m.bags.heading}</h2>
          {bagError ? <InlineAlert tone="error">{bagError}</InlineAlert> : null}
          <ul>{bags.map((b) => <BagCard key={b.id} b={b} lang={lang} busy={bagBusy || !!offlineCopy} onMark={(a) => markBag(b.id, a)} />)}</ul>
        </section>
      ) : null}

      <ConfirmDialog open={confirming} tone="destructive" title={m.confirmTitle}
        description={<><p>{m.confirmBody(boarded, expected, lang)}</p>{remaining > 0 ? <p className="mt-2 font-medium text-ink-primary">{m.confirmRemaining(remaining, lang)}</p> : null}</>}
        confirmLabel={m.confirmYes} cancelLabel={m.confirmNo} onConfirm={endTrip} onCancel={() => setConfirming(false)} />
    </div>
  );
}
