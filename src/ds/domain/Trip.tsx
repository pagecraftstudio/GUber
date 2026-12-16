'use client';
import { useId, useState, type ReactNode } from 'react';
import { Bus, ChevronDown } from 'lucide-react';
import { formatDuration, formatMoney, formatNumber, formatTime, type Lang } from '../format';
import { useDsLang } from '../lang';
import { pillClass } from '../primitives/button-class';
import { RouteLine, type RouteStop } from './RouteLine';

/** Expandable stop list. `load` runs once, on the first open; it returns null when the stops could not be read. */
export interface TripCheckpoints { label: string; loadingLabel: string; errorLabel: string; load: () => Promise<RouteStop[] | null> }

function Checkpoints({ c }: { c: TripCheckpoints }) {
  const id = useId();
  const [open, setOpen] = useState(false);
  const [state, setState] = useState<'idle' | 'loading' | 'error' | RouteStop[]>('idle');
  const toggle = () => {
    setOpen(!open);
    if (open || state !== 'idle') return;
    setState('loading');
    c.load().then((rows) => setState(rows && rows.length > 0 ? rows : 'error'), () => setState('error'));
  };
  return (
    <div className="flex flex-col gap-3">
      <button type="button" aria-expanded={open} aria-controls={id} onClick={toggle} className={pillClass('self-start')}>
        {c.label}<ChevronDown size={16} strokeWidth={1.5} aria-hidden="true" className={open ? 'rotate-180 transition-transform duration-(--duration-ds-feedback) ease-ds' : 'transition-transform duration-(--duration-ds-feedback) ease-ds'} />
      </button>
      <div id={id} hidden={!open}>
        {state === 'loading' ? <p role="status" className="text-[13px] text-ink-muted">{c.loadingLabel}</p> : null}
        {state === 'error' ? <p role="alert" className="text-[13px] text-ink-muted">{c.errorLabel}</p> : null}
        {Array.isArray(state) ? <RouteLine stops={state} /> : null}
      </div>
    </div>
  );
}

export interface TripCardProps {
  /** `tile` is the company mark (D5 allows tenant colour here, already validated by `tenantAccent`). `onClick` opens the operator profile. */
  operator: { name: string; logoUrl?: string | null; tile?: { text: string; accent: string; onAccent: string }; onClick?: () => void; /** e.g. "4.6 (120 ratings)" or "New"; already formatted by the caller. */ ratingLabel?: string; ratingAria?: string };
  departureAt?: string;
  /** Preformatted wall-clock times for sources that store local "HH:MM" strings instead of instants. Win over `departureAt`/`arrivalAt`. */
  departureText?: string;
  arrivalText?: string;
  /** Small extra line under the route. */
  note?: ReactNode;
  /** Who drives and what vehicle; each line renders only when given. `label` is read by screen readers before the value. */
  facts?: { driver?: { name: string; label: string }; vehicle?: { text: string; label: string } };
  /** Collapsed stop list under the route; the stops are fetched on first open. */
  checkpoints?: TripCheckpoints;
  /** Shown under the price (e.g. the go-and-return price). */
  priceNote?: ReactNode;
  /** Shown instead of the amount (e.g. "Free with your plan"). */
  priceLabel?: ReactNode;
  /** Marks a low seat count in warning colour. */
  lowSeats?: boolean;
  /** Day of the trip, already formatted ("Sunday 20 December"). Shown above the times. */
  dateText?: string;
  arrivalAt?: string | null;
  durationMinutes?: number | null;
  seatsLeft?: number | null;
  price?: { amount: number; currency: string } | null;
  stops?: RouteStop[];
  timeZone?: string;
  /** Exactly one action (for example a Button "Select seats"). */
  action: ReactNode;
  lang?: Lang;
  seatsLeftLabel: (formatted: string) => string;
  soldOutLabel: string;
}

/** Operator, departure, arrival, duration, seats left, price, route line, one action. Every field renders only when its data exists (plan 7.4). */
export function TripCard(p: TripCardProps) {
  const lang = useDsLang(p.lang);
  const soldOut = p.seatsLeft === 0;
  return (
    <article className="flex flex-col gap-4 rounded-ds-md border border-line-default bg-surface-card p-5">
      <header className="flex items-center justify-between gap-3">
        <div className="flex min-w-0 items-center gap-3">
          {p.operator.tile ? <span aria-hidden="true" className="flex size-8 shrink-0 items-center justify-center rounded-ds-sm text-[13px] font-medium" style={{ background: p.operator.tile.accent, color: p.operator.tile.onAccent }}>{p.operator.tile.text}</span> : null}
          <div className="min-w-0">
            {p.operator.onClick
              ? <button type="button" onClick={p.operator.onClick} className="truncate rounded-ds-sm text-start text-sm font-medium text-ink-primary underline-offset-4 hover:underline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-focus">{p.operator.name}</button>
              : <p className="truncate text-sm font-medium text-ink-primary">{p.operator.name}</p>}
            {p.operator.ratingLabel ? <p className="mt-0.5 inline-flex max-w-full truncate rounded-full bg-surface-sunken px-2 py-0.5 text-[13px] text-ink-secondary" aria-label={p.operator.ratingAria}>{p.operator.ratingLabel}</p> : null}
          </div>
        </div>
        {p.price ? <div className="shrink-0 text-end"><p className="text-lg font-medium text-ink-primary tabular-nums">{p.priceLabel ?? formatMoney(p.price.amount, p.price.currency, lang)}</p>{p.priceNote ? <p className="text-[13px] text-ink-muted">{p.priceNote}</p> : null}</div> : null}
      </header>
      {p.dateText ? <p className="-mb-2 text-sm font-medium text-ink-secondary">{p.dateText}</p> : null}
      <div className="flex items-baseline gap-3 tabular-nums">
        <span className="text-2xl font-medium text-ink-primary">{p.departureText ?? (p.departureAt ? formatTime(p.departureAt, lang, { timeZone: p.timeZone }) : '')}</span>
        {p.arrivalText || p.arrivalAt ? <><span className="text-ink-muted" aria-hidden="true">–</span><span className="text-2xl font-medium text-ink-primary">{p.arrivalText ?? formatTime(p.arrivalAt as string, lang, { timeZone: p.timeZone })}</span></> : null}
        {p.durationMinutes ? <span className="ms-auto text-[13px] text-ink-muted">{formatDuration(p.durationMinutes, lang)}</span> : null}
      </div>
      {p.stops ? <RouteLine stops={p.stops} size="compact" /> : null}
      {p.checkpoints ? <Checkpoints c={p.checkpoints} /> : null}
      {p.facts?.driver || p.facts?.vehicle ? (
        <ul className="flex flex-wrap gap-x-5 gap-y-2 border-t border-line-default pt-3 text-[13px] text-ink-secondary">
          {p.facts.driver ? <li className="flex items-center gap-2"><span aria-hidden="true" className="flex size-6 items-center justify-center rounded-full bg-surface-sunken text-[11px] font-medium text-ink-primary">{Array.from(p.facts.driver.name)[0]}</span><span className="sr-only">{p.facts.driver.label}: </span>{p.facts.driver.name}</li> : null}
          {p.facts.vehicle ? <li className="flex items-center gap-2"><Bus size={16} strokeWidth={1.5} aria-hidden="true" className="text-ink-muted" /><span className="sr-only">{p.facts.vehicle.label}: </span>{p.facts.vehicle.text}</li> : null}
        </ul>
      ) : null}
      {p.note ? <p className="text-[13px] text-ink-muted">{p.note}</p> : null}
      <footer className="flex items-center justify-between gap-3">
        {p.seatsLeft != null ? <p className={p.lowSeats && !soldOut ? 'text-[13px] font-medium text-status-warning-fg' : 'text-[13px] text-ink-secondary'}>{soldOut ? p.soldOutLabel : p.seatsLeftLabel(formatNumber(p.seatsLeft, lang))}</p> : <span />}
        {p.action}
      </footer>
    </article>
  );
}
