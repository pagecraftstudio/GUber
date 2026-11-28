'use client';
import { useRef } from 'react';
import { FormField, FormResult } from '@/components/dashboard/FormParts';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { fieldErr } from '@/features/dashboard/CreateForms';
import type { FormState } from '@/features/dashboard/form-state';
import { useDashLang } from '@/features/dashboard/lang';
import { useActionForm } from '@/features/dashboard/useActionForm';
import { addShuttleWalkInFormAction, cancelShuttleBookingFormAction, decideShuttleBookingFormAction } from './actionsBoard';
import { OUTCOME_TONE, timeOf } from './boardFormat';
import { SB } from './textBoard';

/** A key that is stable while a press is in flight (a double click replays) and changes after every answer. */
function useKey(state: FormState) {
  const base = useRef(typeof crypto !== 'undefined' && 'randomUUID' in crypto ? crypto.randomUUID() : String(Date.now()));
  return `${base.current}-${state.status === 'idle' ? 0 : state.nonce}`;
}

/** The business answer of the last press, worded for the screen; a real failure uses the shared error box. */
export function OutcomeResult({ state }: { state: FormState }) {
  const lang = useDashLang();
  const t = SB[lang];
  if (state.status === 'success' && state.outcome) {
    const say = t.outcome[state.outcome.code];
    return (
      <div aria-live="polite" aria-atomic="true">
        <InlineAlert tone={OUTCOME_TONE[state.outcome.code] ?? 'info'}>{say ? say(state.outcome, timeOf(lang)) : state.outcome.code}</InlineAlert>
      </div>
    );
  }
  return <FormResult state={state} />;
}

export function DecideForms({ bookingId, canBoard }: { bookingId: string; canBoard: boolean }) {
  const lang = useDashLang();
  const t = SB[lang];
  const ok = useActionForm(decideShuttleBookingFormAction);
  const no = useActionForm(decideShuttleBookingFormAction);
  const okKey = useKey(ok.state);
  const noKey = useKey(no.state);
  return (
    <div className="space-y-2">
      <div className="flex flex-wrap items-start gap-2">
        <form onSubmit={ok.onSubmit}>
          <input type="hidden" name="bookingId" value={bookingId} />
          <input type="hidden" name="decision" value="confirm" />
          <input type="hidden" name="key" value={okKey} />
          <button type="submit" aria-disabled={ok.pending} disabled={!canBoard} className={buttonClass('primary', 'md', false, ok.pending ? 'opacity-60' : undefined)}>{ok.pending ? t.working : t.confirm}</button>
        </form>
        <form onSubmit={no.onSubmit} className="flex flex-wrap items-end gap-2">
          <input type="hidden" name="bookingId" value={bookingId} />
          <input type="hidden" name="decision" value="reject" />
          <input type="hidden" name="key" value={noKey} />
          <FormField name="reason" label={t.rejectReason} error={fieldErr(no.state, lang, 'reason')} />
          <button type="submit" aria-disabled={no.pending} className={buttonClass('secondary', 'md', false, no.pending ? 'opacity-60' : undefined)}>{no.pending ? t.working : t.reject}</button>
        </form>
      </div>
      <OutcomeResult state={ok.state.status === 'idle' ? no.state : ok.state} />
    </div>
  );
}

export function CancelBookingForm({ bookingId }: { bookingId: string }) {
  const lang = useDashLang();
  const t = SB[lang];
  const { state, pending, onSubmit } = useActionForm(cancelShuttleBookingFormAction);
  const key = useKey(state);
  return (
    <details className="rounded-xl border border-line-default p-3">
      <summary className="cursor-pointer text-sm font-medium">{t.cancel}</summary>
      <form onSubmit={onSubmit} className="mt-2 space-y-2">
        <input type="hidden" name="bookingId" value={bookingId} />
        <input type="hidden" name="key" value={key} />
        <p className="text-[13px] text-ink-muted">{t.cancelHint}</p>
        <FormField name="reason" label={t.cancelReason} required error={fieldErr(state, lang, 'reason')} />
        <button type="submit" aria-disabled={pending} className={buttonClass('secondary', 'md', false, pending ? 'opacity-60' : undefined)}>{pending ? t.working : t.cancel}</button>
        <OutcomeResult state={state} />
      </form>
    </details>
  );
}

/** For someone standing at the bus right now. `stations` are the names in travel order; only stations after the current one can be picked. */
export function WalkInForm({ sessionId, stations, currentPos, open }: { sessionId: string; stations: string[]; currentPos: number; open: boolean }) {
  const lang = useDashLang();
  const t = SB[lang];
  const { state, pending, onSubmit } = useActionForm(addShuttleWalkInFormAction, { resetOnSuccess: true });
  const key = useKey(state);
  if (!open) return <p className="text-sm text-ink-secondary">{t.walkInClosed}</p>;
  const ahead = stations.map((name, pos) => ({ name, pos })).filter((s) => s.pos > currentPos);
  return (
    <form onSubmit={onSubmit} className="space-y-3">
      <h3 className="font-bold">{t.walkIn}</h3>
      <p className="text-[13px] text-ink-muted">{t.walkInHint}</p>
      <input type="hidden" name="sessionId" value={sessionId} />
      <input type="hidden" name="key" value={key} />
      <div className="grid gap-3 sm:grid-cols-2">
        <div className="flex flex-col gap-1.5">
          <label htmlFor={`wi-to-${sessionId}`} className="text-sm font-medium text-ink-primary">{t.destination}</label>
          <select id={`wi-to-${sessionId}`} name="toPos" required defaultValue={ahead[0]?.pos} className="rounded-xl border border-line-default bg-surface-card px-3 py-2 text-sm"
            onChange={(e) => { const n = e.currentTarget.form?.elements.namedItem('toName'); if (n instanceof HTMLInputElement) n.value = e.currentTarget.selectedOptions[0]?.text ?? ''; }}>
            {ahead.map((s) => <option key={s.pos} value={s.pos}>{s.name}</option>)}
          </select>
          <input type="hidden" name="toName" defaultValue={ahead[0]?.name ?? ''} />
        </div>
        <FormField dir="ltr" name="seats" label={t.walkInSeats} type="number" min={1} max={20} step="1" inputMode="numeric" defaultValue="1" required error={fieldErr(state, lang, 'seats')} />
      </div>
      <button type="submit" aria-disabled={pending} className={buttonClass('primary', 'md', false, pending ? 'opacity-60' : undefined)}>{pending ? t.working : t.walkInAdd}</button>
      <OutcomeResult state={state} />
    </form>
  );
}
