'use client';
import { useState } from 'react';
import { FormField } from '@/components/dashboard/FormParts';
import { buttonClass } from '@/ds/primitives/button-class';
import { fieldErr } from '@/features/dashboard/CreateForms';
import { useDashLang } from '@/features/dashboard/lang';
import { useActionForm } from '@/features/dashboard/useActionForm';
import { moveShuttleBookingFormAction } from '../actions';
import { ASSIGN } from '../text';
import { OutcomeBox, useKey } from './Forms';

/** A run the booking can move to: same day, same direction, still planned or active. `hops[i]` names segment i of THAT run. */
export type MoveTarget = { id: string; label: string; hops: string[] };

export function MoveBookingForm({ bookingId, targets }: { bookingId: string; targets: MoveTarget[] }) {
  const lang = useDashLang();
  const t = ASSIGN[lang].move;
  const [runId, setRunId] = useState('');
  const { state, pending, onSubmit } = useActionForm(moveShuttleBookingFormAction);
  const key = useKey(state);
  const hops = targets.find((x) => x.id === runId)?.hops ?? [];
  return (
    <details className="rounded-xl border border-line-default p-3">
      <summary className="cursor-pointer text-sm font-medium">{t.summary}</summary>
      <form onSubmit={onSubmit} className="mt-2 space-y-2">
        <input type="hidden" name="bookingId" value={bookingId} />
        <input type="hidden" name="key" value={key} />
        <p className="text-[13px] text-ink-muted">{t.hint}</p>
        <div className="flex flex-col gap-1.5">
          <label htmlFor={`mv-${bookingId}`} className="text-sm font-medium text-ink-primary">{t.pick}</label>
          <select id={`mv-${bookingId}`} name="toRunId" required value={runId} onChange={(e) => setRunId(e.target.value)} className="rounded-xl border border-line-default bg-surface-card px-3 py-2 text-sm">
            <option value="" disabled>—</option>
            {targets.map((x) => <option key={x.id} value={x.id}>{x.label}</option>)}
          </select>
        </div>
        <FormField name="reason" label={ASSIGN[lang].reason} required error={fieldErr(state, lang, 'reason')} />
        <button type="submit" aria-disabled={pending} className={buttonClass('secondary', 'md', false, pending ? 'opacity-60' : undefined)}>{pending ? ASSIGN[lang].working : t.submit}</button>
        <OutcomeBox state={state} seg={(i) => hops[i] ?? `#${i + 1}`} />
      </form>
    </details>
  );
}
