import { fastTripPath, type FastTripRow } from './schema';
import { busWhere, FAST_TRIPS_TEXT, formatFare, type FastTripsLocale } from './text';

/**
 * "Fast trips": the continuous shuttle services, as cards. Pure presentation (no hooks, no fetching): the company site renders it on the server and
 * the marketplace in the browser. A card shows the service, the route, the lowest fare, a Running badge and where each bus is by station.
 * Nothing here can show a plate or a driver: the row type has neither. `showCompany` is for the marketplace (many companies); a company site omits it.
 */
export function FastTripsSection({ rows, locale, showCompany = false, id = 'fast-trips' }: { rows: FastTripRow[]; locale: FastTripsLocale; showCompany?: boolean; id?: string }) {
  if (rows.length === 0) return null;
  const x = FAST_TRIPS_TEXT[locale];
  return (
    <section id={id} aria-labelledby={`${id}-title`} className="mx-auto w-full max-w-5xl px-4 py-[var(--sec-py,2.5rem)]">
      <h2 id={`${id}-title`} className="text-2xl font-semibold">{x.title}</h2>
      <p className="mb-4 text-ink-secondary">{x.subtitle}</p>
      <ul className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {rows.map((r) => (
          <li key={r.service_id} className="flex flex-col rounded-lg border border-line-default bg-surface-card p-4">
            <div className="flex items-start justify-between gap-2">
              <h3 className="font-semibold">{r.service_name}</h3>
              {r.running ? <span className="shrink-0 rounded-full bg-status-success-bg px-2 py-0.5 text-xs font-medium text-status-success-fg">{x.running}</span> : null}
            </div>
            {showCompany ? <p className="text-sm text-ink-secondary">{r.company_name}</p> : null}
            <p className="mt-1 text-sm text-ink-secondary">{r.origin_name} <span aria-hidden>→</span><span className="sr-only">{x.to}</span> {r.destination_name}</p>
            <p className="mt-2 text-xl font-semibold">
              {r.lowest_fare === null ? <span className="text-base font-normal text-ink-secondary">{x.noFare}</span> : <><span className="text-sm font-normal text-ink-secondary">{x.from} </span>{formatFare(r.lowest_fare, r.currency, locale)}</>}
            </p>
            {r.buses.length === 0
              ? <p className="mt-2 text-sm text-ink-secondary">{x.noBus}</p>
              : <ul className="mt-2 space-y-1 text-sm">{r.buses.map((b, i) => <li key={i}>{busWhere(b, locale)}</li>)}</ul>}
            <a href={fastTripPath(r.service_id)} className="mt-3 inline-block self-start rounded-[var(--site-btn-radius,0.375rem)] bg-[var(--site-accent,var(--ds-action-primary))] px-3 py-1.5 text-sm font-medium text-[var(--site-on-accent,var(--ds-action-on-primary))]">{x.cta}</a>
          </li>
        ))}
      </ul>
    </section>
  );
}
