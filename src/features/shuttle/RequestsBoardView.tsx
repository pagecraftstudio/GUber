'use client';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { useDashLang } from '@/features/dashboard/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { BookingTable, RequestRows } from './BookingRows';
import { timeOf } from './boardFormat';
import { SB } from './textBoard';
import type { BoardRun, RequestsBoard } from './types';

const REFRESH_MS = 10_000;

/** The board refreshes itself while the tab is visible and online. A refresh only re-reads; nothing is decided by it. */
function useAutoRefresh() {
  const router = useRouter();
  const [online, setOnline] = useState(true);
  const [at, setAt] = useState<string>(() => new Date().toISOString());
  useEffect(() => {
    const tick = () => {
      if (document.visibilityState !== 'visible' || !navigator.onLine) return;
      router.refresh();
      setAt(new Date().toISOString());
    };
    const sync = () => setOnline(navigator.onLine);
    sync();
    const id = window.setInterval(tick, REFRESH_MS);
    window.addEventListener('online', sync);
    window.addEventListener('offline', sync);
    document.addEventListener('visibilitychange', tick);
    return () => {
      window.clearInterval(id);
      window.removeEventListener('online', sync);
      window.removeEventListener('offline', sync);
      document.removeEventListener('visibilitychange', tick);
    };
  }, [router]);
  return { online, at, refreshNow: () => { router.refresh(); setAt(new Date().toISOString()); } };
}

/** The shuttle has no public listing: this is the address customers use. It is built in the browser so it follows the domain the staff member is on. */
function CustomerLink({ serviceId }: { serviceId: string }) {
  const t = SB[useDashLang()];
  const [origin, setOrigin] = useState('');
  useEffect(() => setOrigin(window.location.origin), []);
  const url = `${origin}/my-bookings/shuttle/${serviceId}`;
  return (
    <div className="space-y-1">
      <label htmlFor="customer-link" className="text-sm font-medium">{t.customerLink}</label>
      <input id="customer-link" readOnly dir="ltr" value={url} onFocus={(e) => e.currentTarget.select()} className="w-full rounded-xl border border-line-default bg-surface-card px-3 py-2 text-sm" />
      <p className="text-[13px] text-ink-muted">{t.customerLinkHint}</p>
    </div>
  );
}

function Hops({ run }: { run: BoardRun }) {
  const t = SB[useDashLang()];
  return (
    <div>
      <p className="mb-1 text-sm font-medium">{t.hops}</p>
      <ol className="flex flex-wrap gap-2 text-[13px]">
        {run.hops.map((h) => (
          <li key={h.pos} className="rounded-xl border border-line-default px-3 py-1.5">
            <span>{h.fromName} → {h.toName}</span>{' '}
            <span dir="ltr" className={h.free === 0 ? 'font-bold' : ''}>{t.hopFree} {h.free}</span> · <span dir="ltr" className="text-ink-muted">{t.hopTaken} {h.taken}</span>
          </li>
        ))}
      </ol>
    </div>
  );
}

function RunCard({ run, canConfirm, showPhone }: { run: BoardRun; canConfirm: boolean; showPhone: boolean }) {
  const lang = useDashLang();
  const t = SB[lang];
  const open = run.bookings.filter((b) => b.status === 'requested');
  const live = run.bookings.filter((b) => b.status === 'confirmed' || b.status === 'boarded');
  const closed = run.bookings.filter((b) => !['requested', 'confirmed', 'boarded'].includes(b.status));
  return (
    <section aria-labelledby={`run-${run.runId}`} className="space-y-4 rounded-2xl border border-line-default bg-surface-card p-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 id={`run-${run.runId}`} className="font-bold">{t.runTitle(run.runNo, run.plate)}</h2>
          <p className="text-sm text-ink-secondary">{t.driver}: {run.driverName} · {t.now}: {run.currentName} · {t.seats}: <span dir="ltr">{run.capacity}</span></p>
        </div>
        <div className="flex items-center gap-2">
          <p className="text-sm">{run.accepting ? t.accepting : (t.notAccepting[run.reason ?? 'run_not_found'] ?? t.notAccepting.run_not_found)}</p>
          <Link href={`/dashboard/shuttle/vehicles/${run.sessionId}`} className={buttonClass('secondary', 'md', false)}>{run.plate}</Link>
        </div>
      </div>
      <Hops run={run} />
      <div className="space-y-2">
        <h3 className="font-bold">{t.requests} <span dir="ltr">({open.length})</span></h3>
        {open.length === 0 ? <p className="text-sm text-ink-secondary">{t.nothingPending}</p> : <RequestRows items={open} canConfirm={canConfirm} showPhone={showPhone} />}
      </div>
      <div className="space-y-2">
        <h3 className="font-bold">{t.confirmed}</h3>
        {live.length === 0 ? <p className="text-sm text-ink-secondary">{t.noneConfirmed}</p> : <BookingTable items={live} canConfirm={canConfirm} showPhone={showPhone} allowCancel />}
      </div>
      <details>
        <summary className="cursor-pointer text-sm font-medium">{t.closed} <span dir="ltr">({closed.length})</span></summary>
        <div className="mt-2">{closed.length === 0 ? <p className="text-sm text-ink-secondary">{t.noneClosed}</p> : <BookingTable items={closed} canConfirm={canConfirm} showPhone={showPhone} allowCancel={false} />}</div>
      </details>
    </section>
  );
}

export type RequestsBoardProps = { services: { id: string; name: string }[]; serviceId: string | null; board: RequestsBoard | null; canConfirm: boolean };

export function RequestsBoardView(p: RequestsBoardProps) {
  const lang = useDashLang();
  const t = SB[lang];
  const { online, at, refreshNow } = useAutoRefresh();
  const board = p.board;
  const active = board?.runs.filter((r) => r.runStatus !== 'finished' && r.runStatus !== 'aborted') ?? [];
  const finished = board?.runs.filter((r) => r.runStatus === 'finished' || r.runStatus === 'aborted') ?? [];
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.subtitle} />
      <div className="flex flex-wrap items-center gap-2">
        <Link href="/dashboard/shuttle" className={buttonClass('secondary', 'md', false)}>{t.back}</Link>
        {p.services.map((s) => (
          <Link key={s.id} href={`/dashboard/shuttle/requests?service=${s.id}`} aria-current={s.id === p.serviceId ? 'page' : undefined}
            className={buttonClass(s.id === p.serviceId ? 'primary' : 'secondary', 'md', false)}>{s.name}</Link>
        ))}
      </div>
      {p.serviceId && <CustomerLink serviceId={p.serviceId} />}
      {!online && <InlineAlert tone="warning">{t.offline}</InlineAlert>}
      {p.services.length === 0 ? <p className="text-sm text-ink-secondary">{t.noService}</p>
        : !board?.day ? <p className="text-sm text-ink-secondary">{t.noDay}</p> : (
          <>
            <p className="text-sm font-medium" aria-live="polite">{t.pending(board.pending)}</p>
            {board.day.status !== 'open' && <InlineAlert tone="warning">{t.dayNotOpen}</InlineAlert>}
            {active.map((r) => <RunCard key={r.runId} run={r} canConfirm={p.canConfirm && board.day?.status === 'open'} showPhone={board.canSeePhone} />)}
            {finished.length > 0 && (
              <details>
                <summary className="cursor-pointer text-sm font-medium">{t.finishedRuns} <span dir="ltr">({finished.length})</span></summary>
                <div className="mt-3 space-y-4">{finished.map((r) => <RunCard key={r.runId} run={r} canConfirm={false} showPhone={board.canSeePhone} />)}</div>
              </details>
            )}
          </>
        )}
      <p className="text-[13px] text-ink-muted">{t.updated} <span dir="ltr" suppressHydrationWarning>{timeOf(lang)(at)}</span> · {t.autoRefresh} <button type="button" onClick={refreshNow} className="underline">{t.refreshNow}</button></p>
    </div>
  );
}
