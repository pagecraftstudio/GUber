'use client';
import { pillClass } from '@/ds/primitives/button-class';
import Link from 'next/link';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { useDashLang } from '@/features/dashboard/lang';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { timeOf } from '@/features/shuttle/boardFormat';
import { useAutoRefresh } from '@/features/shuttle/useAutoRefresh';
import { SB } from '@/features/shuttle/textBoard';
import type { OverviewSession, ShuttleOverview } from '@/features/shuttle/types';
import type { AssignmentRow } from '../types';
import { ASSIGN } from '../text';
import { HaltForm, ReplaceDriverForm, ReplaceVehicleForm, ResumeForm } from './Forms';

export type AssignmentsViewProps = {
  services: { id: string; name: string }[]; serviceId: string | null; overview: ShuttleOverview | null; haltedIds: string[]; history: AssignmentRow[];
  buses: { id: string; plate: string; capacity: number }[]; drivers: { id: string; name: string }[]; canAssign: boolean; canConfig: boolean;
};

function SessionCard({ s, p, stations, open }: { s: OverviewSession; p: AssignmentsViewProps; stations: string[]; open: boolean }) {
  const lang = useDashLang();
  const t = ASSIGN[lang];
  const time = timeOf(lang);
  const halted = p.haltedIds.includes(s.id);
  const live = p.overview?.sessions.filter((x) => x.state !== 'completed') ?? [];
  const busyBuses = new Set(live.map((x) => x.busId));
  const busyDrivers = new Set(live.map((x) => x.driverId));
  const buses = p.buses.filter((b) => !busyBuses.has(b.id)).map((b) => ({ id: b.id, label: `${b.plate} (${b.capacity})` }));
  const drivers = p.drivers.filter((d) => !busyDrivers.has(d.id)).map((d) => ({ id: d.id, label: d.name }));
  const seg = (i: number) => (stations[i] !== undefined && stations[i + 1] !== undefined ? `${stations[i]} → ${stations[i + 1]}` : `#${i + 1}`);
  const mine = p.history.filter((h) => h.sessionId === s.id);
  const atStation = s.state === 'ready' || s.state === 'loading' || s.state === 'arrived';
  return (
    <section aria-labelledby={`as-${s.id}`} className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 id={`as-${s.id}`} className="font-bold" dir="ltr">{s.plate}</h2>
          <p className="text-sm text-ink-secondary">{t.driver}: {s.driverName} · {t.state}: {halted ? t.halted : t.state_[s.state]} · {t.station}: {s.stationName}</p>
        </div>
        <Link href={`/dashboard/shuttle/vehicles/${s.id}`} className={buttonClass('secondary', 'md', false)}>{s.plate}</Link>
      </div>
      {halted && <InlineAlert tone="warning">{t.haltedNote}</InlineAlert>}
      {open && (
        <div className="grid gap-3 sm:grid-cols-2">
          {p.canAssign && <ReplaceDriverForm sessionId={s.id} drivers={drivers} seg={seg} />}
          {p.canAssign && atStation && <ReplaceVehicleForm sessionId={s.id} buses={buses} seg={seg} />}
          {p.canConfig && s.state === 'in_transit' && <HaltForm sessionId={s.id} seg={seg} />}
          {p.canConfig && halted && <ResumeForm sessionId={s.id} buses={buses} seg={seg} />}
        </div>
      )}
      <details>
        <summary className="cursor-pointer text-sm font-medium">{t.history} <span dir="ltr">({mine.length})</span></summary>
        {mine.length === 0 ? <p className="mt-2 text-sm text-ink-secondary">{t.noHistory}</p> : (
          <div className="mt-2 overflow-x-auto"><table className="w-full text-sm">
            <thead><tr>{[t.bus, t.driver, t.since, t.to, t.reason].map((h) => <th key={h} scope="col" className="p-2 text-start font-medium">{h}</th>)}</tr></thead>
            <tbody>{mine.map((h) => (
              <tr key={h.id} className="border-t border-line-default">
                <td className="p-2" dir="ltr">{h.plate}</td><td className="p-2">{h.driverName}</td>
                <td className="p-2" dir="ltr">{time(h.from)}</td><td className="p-2" dir="ltr">{h.to ? time(h.to) : t.now}</td><td className="p-2">{h.reason}</td>
              </tr>))}</tbody>
          </table></div>
        )}
      </details>
    </section>
  );
}

export function AssignmentsView(p: AssignmentsViewProps) {
  const lang = useDashLang();
  const t = ASSIGN[lang];
  const sb = SB[lang];
  const { online, at, refreshNow } = useAutoRefresh();
  const day = p.overview?.day ?? null;
  const stations = day?.stations.map((s) => s.name) ?? [];
  const live = p.overview?.sessions.filter((x) => x.state !== 'completed') ?? [];
  return (
    <div className="space-y-6">
      <PageHeaderMasar title={t.title} description={t.intro} />
      <div className="flex flex-wrap items-center gap-2">
        <Link href="/dashboard/shuttle" className={buttonClass('secondary', 'md', false)}>{t.back}</Link>
        {p.services.map((s) => (
          <Link key={s.id} href={`/dashboard/shuttle/assignments?service=${s.id}`} aria-current={s.id === p.serviceId ? 'page' : undefined}
            className={buttonClass(s.id === p.serviceId ? 'primary' : 'secondary', 'md', false)}>{s.name}</Link>
        ))}
      </div>
      {!online && <InlineAlert tone="warning">{sb.offline}</InlineAlert>}
      {p.services.length === 0 ? <p className="text-sm text-ink-secondary">{t.noService}</p>
        : !day ? <p className="text-sm text-ink-secondary">{t.noDay}</p> : (
          <>
            {day.status !== 'open' && <InlineAlert tone="warning">{t.dayNotOpen}</InlineAlert>}
            {live.length === 0 ? <p className="text-sm text-ink-secondary">{t.noSessions}</p>
              : live.map((s) => <SessionCard key={s.id} s={s} p={p} stations={stations} open={day.status === 'open'} />)}
          </>
        )}
      <p className="text-[13px] text-ink-muted">{sb.updated} <span dir="ltr" suppressHydrationWarning>{timeOf(lang)(at)}</span> · {sb.autoRefresh} <button type="button" onClick={refreshNow} className={pillClass()}>{sb.refreshNow}</button></p>
    </div>
  );
}
