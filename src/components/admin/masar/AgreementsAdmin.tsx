'use client';
import { useActionState } from 'react';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { IDLE } from '@/features/admin/action-state';
import { proposeAgreementAction, setAgreementStatusAction } from '@/features/agents/agreements';
import type { AgreementAdminRow } from '@/features/agents/agreements-data';
import { AdminField } from './fields';

type Opt = { id: string; name: string };
const NEXT: Record<string, { status: string; label: string }[]> = {
  active: [{ status: 'suspended', label: 'Suspend' }, { status: 'terminated', label: 'End' }],
  suspended: [{ status: 'active', label: 'Reactivate' }, { status: 'terminated', label: 'End' }],
  proposed: [{ status: 'terminated', label: 'Withdraw' }],
};
const sel = 'mt-1 block w-full rounded-ds-md border border-line-default bg-surface-card px-2 py-2 text-ink-primary';
const pct = (n: number) => `${+(n * 100).toFixed(2)}%`;

function ProposeForm({ agents, companies }: { agents: Opt[]; companies: Opt[] }) {
  const [state, action, pending] = useActionState(proposeAgreementAction, IDLE);
  return (
    <form action={action} className="space-y-3 rounded-ds-md border border-line-default bg-surface-card p-4">
      <h2 className="text-base font-medium text-ink-primary">Propose an agreement</h2>
      {state.status === 'ok' ? <InlineAlert tone="success">{state.message}</InlineAlert> : null}
      {state.status === 'error' ? <InlineAlert tone="error">{state.message}</InlineAlert> : null}
      <div className="grid gap-3 sm:grid-cols-2">
        <label className="text-sm text-ink-secondary">Agent<select name="agentId" required className={sel}>{agents.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select></label>
        <label className="text-sm text-ink-secondary">Company<select name="companyId" required className={sel}>{companies.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select></label>
        <AdminField label="Base commission %" name="base" type="number" required defaultValue="5" />
        <AdminField label="Lowest the company may set %" name="min" type="number" required defaultValue="2" />
        <AdminField label="Highest the company may set %" name="max" type="number" required defaultValue="10" />
        <label className="text-sm text-ink-secondary">Settlement<select name="cycle" className={sel} defaultValue="weekly"><option value="weekly">Weekly</option><option value="biweekly">Every two weeks</option><option value="monthly">Monthly</option></select></label>
      </div>
      <fieldset className="flex gap-4 text-sm text-ink-primary"><legend className="text-sm text-ink-secondary">Payment modes</legend>
        <label className="flex items-center gap-2"><input type="checkbox" name="modes" value="cash" defaultChecked />Cash</label>
        <label className="flex items-center gap-2"><input type="checkbox" name="modes" value="prepaid" defaultChecked />Prepaid wallet</label>
      </fieldset>
      <Button type="submit" disabled={pending || agents.length === 0 || companies.length === 0}>{pending ? 'Sending…' : 'Send proposal'}</Button>
    </form>
  );
}

export function AgreementsAdmin({ agreements, agents, companies, isSuper }: { agreements: AgreementAdminRow[]; agents: Opt[]; companies: Opt[]; isSuper: boolean }) {
  return (
    <section className="space-y-4">
      <h2 className="text-xl font-medium text-ink-primary">Agreements</h2>
      {isSuper ? <ProposeForm agents={agents} companies={companies} /> : null}
      {agreements.length === 0 ? <p className="text-sm text-ink-secondary">No agreements yet.</p> : (
        <ul className="space-y-3">
          {agreements.map((a) => (
            <li key={a.id} className="flex flex-wrap items-center justify-between gap-3 rounded-ds-md border border-line-default bg-surface-card p-4">
              <div className="min-w-0">
                <p className="text-base font-medium text-ink-primary"><bdi>{a.agentName}</bdi> · <bdi>{a.companyName}</bdi> <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{a.status}</span></p>
                <p className="text-sm text-ink-secondary tabular-nums">Commission {pct(a.rate)} (range {pct(a.min)}–{pct(a.max)}) · {a.modes.join(', ')}</p>
              </div>
              {isSuper ? <div className="flex gap-2">{(NEXT[a.status] ?? []).map((n) => (
                <form key={n.status} action={setAgreementStatusAction}><input type="hidden" name="id" value={a.id} /><input type="hidden" name="status" value={n.status} /><Button type="submit" variant="secondary">{n.label}</Button></form>
              ))}</div> : null}
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
