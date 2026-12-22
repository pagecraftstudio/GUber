'use client';
import { useActionState } from 'react';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { IDLE } from '@/features/admin/action-state';
import { platformDecideAction, setApproverAction, walletTopupAction } from '@/features/agents/platform-money';
import type { Approver, QueueItem, TopupPair, WalletAdminRow } from '@/features/agents/platform-money-data';
import { AdminField } from './fields';

const egp = (n: number) => `${n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} EGP`;
const when = (iso: string) => new Date(iso).toLocaleString('en-GB', { timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short' });
const sel = 'mt-1 block w-full rounded-ds-md border border-line-default bg-surface-card px-2 py-2 text-ink-primary';

function QueueCard({ q }: { q: QueueItem }) {
  const [state, action, pending] = useActionState(platformDecideAction, IDLE);
  return (
    <li className="space-y-2 rounded-ds-md border border-line-default bg-surface-card p-4">
      <p className="text-base font-medium text-ink-primary"><bdi>{q.agent}</bdi> → <bdi>{q.company}</bdi></p>
      <p className="text-sm text-ink-secondary tabular-nums"><bdi>{q.route}</bdi> · {when(q.departureAt)} · {q.seats} · asked {when(q.createdAt)} · seats held until {when(q.holdExpiresAt)}</p>
      <form action={action} className="flex flex-wrap items-end gap-2">
        <input type="hidden" name="id" value={q.id} />
        <input name="reason" required minLength={3} maxLength={500} placeholder="Reason" aria-label="Reason" className="w-64 rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-sm text-ink-primary" />
        <Button type="submit" name="approve" value="yes" disabled={pending}>Approve</Button>
        <Button type="submit" name="approve" value="no" variant="secondary" disabled={pending}>Reject</Button>
        {state.status !== 'idle' ? <p role={state.status === 'error' ? 'alert' : 'status'} className="w-full text-sm text-ink-secondary">{state.message}</p> : null}
      </form>
    </li>
  );
}

function TopupForm({ pairs, keyValue }: { pairs: TopupPair[]; keyValue: string }) {
  const [state, action, pending] = useActionState(walletTopupAction, IDLE);
  return (
    <form action={action} className="space-y-3 rounded-ds-md border border-line-default bg-surface-card p-4">
      <h3 className="text-base font-medium text-ink-primary">Record a wallet top-up</h3>
      <p className="text-sm text-ink-secondary">The agent paid this amount to the company. MALAKY only records the receipt; the company holds the money.</p>
      {state.status === 'ok' ? <InlineAlert tone="success">{state.message}</InlineAlert> : null}
      {state.status === 'error' ? <InlineAlert tone="error">{state.message}</InlineAlert> : null}
      <input type="hidden" name="key" value={keyValue} />
      <div className="grid gap-3 sm:grid-cols-3">
        <label className="text-sm text-ink-secondary">Agent and company<select name="pair" required className={sel}>{pairs.map((x) => <option key={x.value} value={x.value}>{x.label}</option>)}</select></label>
        <AdminField label="Amount (EGP)" name="amount" type="number" required />
        <AdminField label="Bank reference" name="reference" required maxLength={80} />
      </div>
      <Button type="submit" disabled={pending || pairs.length === 0}>{pending ? 'Recording…' : 'Record top-up'}</Button>
    </form>
  );
}

export function AgentsPlatformMoney({ queue, wallets, approvers, pairs, topupKey, isSuper }: { queue: QueueItem[] | null; wallets: WalletAdminRow[]; approvers: Approver[] | null; pairs: TopupPair[]; topupKey: string; isSuper: boolean }) {
  return (
    <section className="space-y-6">
      {queue ? (
        <div className="space-y-3"><h2 className="text-xl font-medium text-ink-primary">Booking requests the company did not answer</h2>
          <p className="text-sm text-ink-secondary">Shown after 10 minutes of company silence. Every decision needs a reason and is audited.</p>
          {queue.length === 0 ? <p className="text-sm text-ink-secondary">Nothing waiting.</p> : <ul className="space-y-3">{queue.map((q) => <QueueCard key={q.id} q={q} />)}</ul>}
        </div>
      ) : null}
      <div className="space-y-3"><h2 className="text-xl font-medium text-ink-primary">Agent wallets</h2>
        {isSuper ? <TopupForm pairs={pairs} keyValue={topupKey} /> : null}
        {wallets.length === 0 ? <p className="text-sm text-ink-secondary">No wallets yet.</p> : (
          <ul className="space-y-2">{wallets.map((w) => <li key={w.id} className="rounded-ds-md border border-line-default bg-surface-card p-3 text-sm"><bdi className="font-medium text-ink-primary">{w.agent}</bdi> · <bdi>{w.company}</bdi> · <span className="tabular-nums text-ink-secondary">available {egp(w.available)} · reserved {egp(w.reserved)}</span></li>)}</ul>)}
      </div>
      {approvers ? (
        <div className="space-y-3"><h2 className="text-xl font-medium text-ink-primary">Who may decide for silent companies</h2>
          <ul className="space-y-2">{approvers.map((a) => (
            <li key={a.id} className="flex flex-wrap items-center justify-between gap-2 rounded-ds-md border border-line-default bg-surface-card p-3 text-sm">
              <span><bdi className="font-medium text-ink-primary">{a.email}</bdi> <span className="text-ink-secondary">· {a.role}</span></span>
              <form action={setApproverAction}><input type="hidden" name="id" value={a.id} /><input type="hidden" name="allowed" value={a.canDecide ? 'no' : 'yes'} /><Button type="submit" variant="secondary">{a.canDecide ? 'Remove approval right' : 'Allow'}</Button></form>
            </li>))}</ul>
        </div>
      ) : null}
    </section>
  );
}
