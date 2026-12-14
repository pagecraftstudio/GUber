'use client';
import { pillClass } from '@/ds/primitives/button-class';
import Link from 'next/link';
import { formatMoney } from '@/ds/format';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { useDashLang } from '@/features/dashboard/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { timeOf } from './boardFormat';
import { manifestGroups, manifestTotals } from './manifestGroups';
import { MT } from './textManifest';
import type { BoardBooking, BoardRun, RequestsBoard } from './types';
import { useAutoRefresh } from './useAutoRefresh';

/** unpaid: booking id -> balance, only for viewers who hold shuttle.cash (null for everyone else: the payment column is then hidden). */
export type ManifestProps = { services: { id: string; name: string }[]; serviceId: string | null; board: RequestsBoard | null; unpaid: Record<string, number> | null };

function Row({ b, unpaid, showPhone }: { b: BoardBooking; unpaid: Record<string, number> | null; showPhone: boolean }) {
  const lang = useDashLang(); const t = MT[lang];
  const owed = unpaid?.[b.id];
  return (
    <tr className="border-t border-line-default align-top">
      <td className="py-2 pe-3">{b.customerName ?? t.anonymous}{b.source === 'walk_in' && b.customerName ? ` (${t.walkInTag})` : ''}{showPhone && b.customerPhone && <span dir="ltr" className="block text-[13px] text-ink-muted">{b.customerPhone}</span>}</td>
      <td className="py-2 pe-3">{b.fromName} → {b.toName}</td>
      <td className="py-2 pe-3" dir="ltr">{b.seats}</td>
      <td className="py-2 pe-3">{b.liveTickets > 0 ? t.ticketOk(b.liveTickets) : t.ticketNone}</td>
      {unpaid && <td className="py-2">{b.status !== 'completed' ? '' : owed ? <span className="font-medium text-status-error-fg">{t.unpaid(formatMoney(owed, 'EGP', lang))}</span> : t.settled}</td>}
    </tr>
  );
}

function RunManifest({ run, unpaid, showPhone }: { run: BoardRun; unpaid: Record<string, number> | null; showPhone: boolean }) {
  const lang = useDashLang(); const t = MT[lang];
  const groups = manifestGroups(run); const tot = manifestTotals(run);
  return (
    <section aria-labelledby={`mf-${run.runId}`} className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-5">
      <header>
        <h2 id={`mf-${run.runId}`} className="font-bold">{t.runTitle(run.runNo, run.plate)}</h2>
        <p className="text-[13px] text-ink-muted">{t.driver}: {run.driverName} · {t.now} {run.currentName} · {t.onboard(tot.onboard)} · {t.waiting(tot.waiting)}</p>
      </header>
      {groups.length === 0 ? <p className="text-sm text-ink-secondary">{t.empty}</p> : groups.map((g) => (
        <div key={`${g.phase}-${g.stationName}`} className="overflow-x-auto">
          <h3 className="text-sm font-semibold">{t.phase[g.phase]} · {t.at(g.phase, g.stationName)} <span dir="ltr" className="text-ink-muted">({g.seats})</span></h3>
          <table className="mt-1 w-full text-start text-sm">
            <thead className="sr-only"><tr><th scope="col">{t.passenger}</th><th scope="col">{t.trip}</th><th scope="col">{t.seats}</th><th scope="col">{t.ticket}</th>{unpaid && <th scope="col">{t.payment}</th>}</tr></thead>
            <tbody>{g.bookings.map((b) => <Row key={b.id} b={b} unpaid={unpaid} showPhone={showPhone} />)}</tbody>
          </table>
        </div>
      ))}
    </section>
  );
}

export function ManifestView(p: ManifestProps) {
  const lang = useDashLang(); const t = MT[lang];
  const { online, at, refreshNow } = useAutoRefresh();
  const runs = p.board?.runs ?? [];
  const active = runs.filter((r) => r.runStatus !== 'finished' && r.runStatus !== 'aborted'); const finished = runs.filter((r) => !active.includes(r));
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.subtitle} />
      <div className="flex flex-wrap items-center gap-2">
        <Link href="/dashboard/shuttle" className={buttonClass('secondary', 'md', false)}>{t.back}</Link>
        {p.services.length > 1 && p.services.map((s) => (
          <Link key={s.id} href={`/dashboard/shuttle/manifest?service=${s.id}`} aria-current={s.id === p.serviceId ? 'page' : undefined} className={buttonClass(s.id === p.serviceId ? 'primary' : 'secondary', 'md', false)}>{s.name}</Link>
        ))}
      </div>
      {!online && <InlineAlert tone="warning">{t.offline}</InlineAlert>}
      {p.services.length === 0 ? <p className="text-sm text-ink-secondary">{t.noService}</p>
        : !p.board?.day ? <p className="text-sm text-ink-secondary">{t.noDay}</p>
        : runs.length === 0 ? <p className="text-sm text-ink-secondary">{t.noRuns}</p> : (
          <>
            {active.map((r) => <RunManifest key={r.runId} run={r} unpaid={p.unpaid} showPhone={p.board?.canSeePhone === true} />)}
            {finished.length > 0 && (
              <details><summary className="cursor-pointer text-sm font-medium">{t.finishedRuns} <span dir="ltr">({finished.length})</span></summary>
                <div className="mt-3 space-y-4">{finished.map((r) => <RunManifest key={r.runId} run={r} unpaid={p.unpaid} showPhone={p.board?.canSeePhone === true} />)}</div></details>
            )}
          </>
        )}
      <p className="text-[13px] text-ink-muted">{t.updated} <span dir="ltr" suppressHydrationWarning>{timeOf(lang)(at)}</span> · {t.autoRefresh} <button type="button" onClick={refreshNow} className={pillClass()}>{t.refreshNow}</button></p>
    </div>
  );
}
