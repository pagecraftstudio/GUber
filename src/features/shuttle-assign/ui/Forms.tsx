'use client';
import { useRef, type ReactNode } from 'react';
import { FormField, FormResult } from '@/components/dashboard/FormParts';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { buttonClass } from '@/ds/primitives/button-class';
import { fieldErr } from '@/features/dashboard/CreateForms';
import type { FormState } from '@/features/dashboard/form-state';
import { useDashLang } from '@/features/dashboard/lang';
import { useActionForm } from '@/features/dashboard/useActionForm';
import { haltShuttleSessionFormAction, replaceShuttleDriverFormAction, replaceShuttleVehicleFormAction, resumeShuttleSessionFormAction } from '../actions';
import { ASSIGN, OUTCOME_TONE, type SegName } from '../text';

/** A key that is stable while a press is in flight (a double click replays) and changes after every answer. */
export function useKey(state: FormState) {
  const base = useRef(typeof crypto !== 'undefined' && 'randomUUID' in crypto ? crypto.randomUUID() : String(Date.now()));
  return `${base.current}-${state.status === 'idle' ? 0 : state.nonce}`;
}

/** The business answer of the last press, worded for the screen; a real failure uses the shared error box. */
export function OutcomeBox({ state, seg }: { state: FormState; seg: SegName }) {
  const t = ASSIGN[useDashLang()];
  if (state.status === 'success' && state.outcome) {
    const say = t.outcome[state.outcome.code] ?? t.outcome.unknown_outcome!;
    return <div aria-live="polite" aria-atomic="true"><InlineAlert tone={OUTCOME_TONE[state.outcome.code] ?? 'warning'}>{say(state.outcome, seg)}</InlineAlert></div>;
  }
  return <FormResult state={state} />;
}

type Option = { id: string; label: string };

/** One collapsible form: hidden ids + (optional) a picker + a required reason + the submit button. */
function ReasonForm(p: {
  action: (prev: FormState, fd: FormData) => Promise<FormState>; summary: string; hint: string; submit: string; hidden: Record<string, string>;
  pick?: { name: string; label: string; options: Option[] }; seg: SegName; danger?: boolean; children?: ReactNode;
}) {
  const lang = useDashLang();
  const t = ASSIGN[lang];
  const { state, pending, onSubmit } = useActionForm(p.action);
  const key = useKey(state);
  const hasPick = !p.pick || p.pick.options.length > 0;
  return (
    <details className="rounded-xl border border-line-default p-3">
      <summary className="cursor-pointer text-sm font-medium">{p.summary}</summary>
      <form onSubmit={onSubmit} className="mt-2 space-y-2">
        {Object.entries(p.hidden).map(([name, value]) => <input key={name} type="hidden" name={name} value={value} />)}
        <input type="hidden" name="key" value={key} />
        <p className="text-[13px] text-ink-muted">{p.hint}</p>
        {p.pick && (hasPick ? (
          <div className="flex flex-col gap-1.5">
            <label htmlFor={`${p.pick.name}-${p.hidden.sessionId}`} className="text-sm font-medium text-ink-primary">{p.pick.label}</label>
            <select id={`${p.pick.name}-${p.hidden.sessionId}`} name={p.pick.name} required defaultValue="" className="rounded-xl border border-line-default bg-surface-card px-3 py-2 text-sm">
              <option value="" disabled>—</option>
              {p.pick.options.map((o) => <option key={o.id} value={o.id}>{o.label}</option>)}
            </select>
          </div>
        ) : <p className="text-sm text-ink-secondary">{t.noOptions}</p>)}
        <FormField name="reason" label={t.reason} required error={fieldErr(state, lang, 'reason')} />
        {p.children}
        <button type="submit" aria-disabled={pending || !hasPick} disabled={!hasPick} className={buttonClass(p.danger ? 'secondary' : 'primary', 'md', false, pending ? 'opacity-60' : undefined)}>{pending ? t.working : p.submit}</button>
        <OutcomeBox state={state} seg={p.seg} />
      </form>
    </details>
  );
}

export function ReplaceDriverForm({ sessionId, drivers, seg }: { sessionId: string; drivers: Option[]; seg: SegName }) {
  const t = ASSIGN[useDashLang()].driverSwap;
  return <ReasonForm action={replaceShuttleDriverFormAction} summary={t.summary} hint={t.hint} submit={t.submit} hidden={{ sessionId }} pick={{ name: 'newDriverId', label: t.pick, options: drivers }} seg={seg} />;
}
export function ReplaceVehicleForm({ sessionId, buses, seg }: { sessionId: string; buses: Option[]; seg: SegName }) {
  const t = ASSIGN[useDashLang()].busSwap;
  return <ReasonForm action={replaceShuttleVehicleFormAction} summary={t.summary} hint={t.hint} submit={t.submit} hidden={{ sessionId }} pick={{ name: 'newBusId', label: t.pick, options: buses }} seg={seg} />;
}
export function HaltForm({ sessionId, seg }: { sessionId: string; seg: SegName }) {
  const t = ASSIGN[useDashLang()].halt;
  return <ReasonForm action={haltShuttleSessionFormAction} summary={t.summary} hint={t.hint} submit={t.submit} hidden={{ sessionId }} seg={seg} danger />;
}
export function ResumeForm({ sessionId, buses, seg }: { sessionId: string; buses: Option[]; seg: SegName }) {
  const t = ASSIGN[useDashLang()].resume;
  return <ReasonForm action={resumeShuttleSessionFormAction} summary={t.summary} hint={t.hint} submit={t.submit} hidden={{ sessionId }} pick={{ name: 'newBusId', label: t.pick, options: buses }} seg={seg} />;
}
