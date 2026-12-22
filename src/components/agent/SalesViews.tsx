import { EmptyState, ErrorState } from '@/ds/feedback/States';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { Input } from '@/ds/primitives/Input';
import { cancelRequestAction, recordCashAction, requestRefundAction } from '@/features/agents/portal/actions';
import { createSaleAction } from '@/features/agents/portal/actions';
import { Field } from '@/ds/primitives/Field';
import { Select } from '@/ds/primitives/Input';
import { TicketsPanel } from './TicketsPanel';
import type { Branch, RefundRequest, SaleRequest, SellableTrip, Settlement, Wallet } from '@/features/agents/portal/schema';

type Failed = { error: string };
const NOTICE: Record<string, { tone: 'success' | 'error'; text: string }> = {
  saved: { tone: 'success', text: 'Done.' },
  rule: { tone: 'error', text: 'That is not possible in the sale\'s current state.' },
  missing: { tone: 'error', text: 'Sale not found.' },
  error: { tone: 'error', text: 'That could not be done. Try again.' },
};
const Notice = ({ n }: { n: string | null }) => (n && NOTICE[n] ? <InlineAlert tone={NOTICE[n].tone}>{NOTICE[n].text}</InlineAlert> : null);
const egp = (n: number) => `${n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} EGP`;
const when = (iso: string) => new Date(iso).toLocaleString('en-GB', { timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short' });
const STATUS: Record<string, string> = {
  pending_approval: 'Waiting for the company', approved_awaiting_payment: 'Approved, waiting for payment', confirmed: 'Paid and confirmed', rejected: 'Rejected', expired: 'Expired', cancelled: 'Cancelled',
};
const Pill = ({ children }: { children: string }) => <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{children}</span>;

export function SalesView({ sales, refunds, canCancel, canCollect, notice }: { sales: SaleRequest[] | Failed; refunds: RefundRequest[]; canCancel: boolean; canCollect: boolean; notice: string | null }) {
  const open = new Map(refunds.filter((r) => r.status === 'requested').map((r) => [r.requestId, r]));
  const lastRefund = new Map(refunds.map((r) => [r.requestId, r]));
  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-medium text-ink-primary">Sales</h1>
      <Notice n={notice} />
      {'error' in sales ? <ErrorState title="Sales could not be loaded" description={sales.error} /> : sales.length === 0 ? (
        <EmptyState title="No sales yet" description="Booking requests you create appear here with their payment and refund state." />
      ) : (
        <ul className="space-y-3">
          {sales.map((s) => {
            const rf = lastRefund.get(s.id);
            return (
              <li key={s.id} className="space-y-2 rounded-ds-md border border-line-default bg-surface-card p-4">
                <p className="text-base font-medium"><span dir="ltr">{s.reference}</span><Pill>{STATUS[s.status] ?? s.status}</Pill><Pill>{s.mode === 'prepaid' ? 'Prepaid wallet' : 'Cash'}</Pill></p>
                <p className="text-sm text-ink-secondary"><bdi>{s.customer}</bdi> · <bdi>{s.company}</bdi> · <bdi>{s.route}</bdi> · {when(s.departureAt)} · {s.seats} {s.seats === 1 ? 'seat' : 'seats'} · <span className="tabular-nums">{egp(s.total)}</span></p>
                {s.status === 'approved_awaiting_payment' && s.holdExpiresAt ? <p className="text-sm text-ink-secondary">Seats held until {when(s.holdExpiresAt)}.</p> : null}
                {s.status === 'confirmed' ? <TicketsPanel requestId={s.id} /> : null}
                {s.reason ? <p className="text-sm text-ink-secondary">Company note: <bdi>{s.reason}</bdi></p> : null}
                {rf ? <p className="text-sm text-ink-secondary">Refund {rf.status === 'requested' ? 'requested, waiting for the company' : rf.status}. Policy allows <span className="tabular-nums">{egp(rf.policyAllowed)}</span> ({rf.windowHours} h before departure).{rf.decisionReason ? <> Company note: <bdi>{rf.decisionReason}</bdi></> : null}</p> : null}
                <div className="flex flex-wrap items-end gap-3">
                  {canCollect && s.mode === 'cash' && s.status === 'approved_awaiting_payment' ? (
                    <form action={recordCashAction} className="flex items-end gap-2"><input type="hidden" name="requestId" value={s.id} /><Input name="reference" placeholder="Receipt no." maxLength={120} aria-label="Receipt number" /><Button type="submit">Record cash</Button></form>
                  ) : null}
                  {canCancel && (s.status === 'pending_approval' || s.status === 'approved_awaiting_payment') ? (
                    <form action={cancelRequestAction}><input type="hidden" name="requestId" value={s.id} /><Button type="submit" variant="secondary">Cancel request</Button></form>
                  ) : null}
                  {canCancel && s.status === 'confirmed' && !open.has(s.id) ? (
                    <form action={requestRefundAction} className="flex items-end gap-2"><input type="hidden" name="requestId" value={s.id} /><Input name="reason" placeholder="Reason" maxLength={500} aria-label="Refund reason" /><Button type="submit" variant="secondary">Request refund</Button></form>
                  ) : null}
                </div>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}

export function MoneyView({ wallets, settlements }: { wallets: Wallet[] | Failed | null; settlements: Settlement[] | Failed | null }) {
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">Money</h1>
      {wallets ? (
        <section className="space-y-3"><h2 className="text-lg font-medium">Wallets</h2>
          {'error' in wallets ? <ErrorState title="Wallets could not be loaded" description={wallets.error} /> : wallets.length === 0 ? <EmptyState title="No wallet yet" description="MALAKY records a top-up you paid to a company; the wallet then appears here." /> : (
            <ul className="space-y-3">{wallets.map((w) => (
              <li key={w.id} className="rounded-ds-md border border-line-default bg-surface-card p-4"><p className="text-base font-medium"><bdi>{w.company}</bdi>{w.status !== 'active' ? <Pill>{w.status}</Pill> : null}</p>
                <p className="text-sm text-ink-secondary tabular-nums">Available {egp(w.available)} · Reserved {egp(w.reserved)}</p></li>))}</ul>)}
        </section>
      ) : null}
      {settlements ? (
        <section className="space-y-3"><h2 className="text-lg font-medium">Settlements</h2>
          {'error' in settlements ? <ErrorState title="Settlements could not be loaded" description={settlements.error} /> : settlements.length === 0 ? <EmptyState title="No settlements yet" description="The company settles your sales per period. Each settlement shows what you owe or are owed." /> : (
            <ul className="space-y-3">{settlements.map((x) => (
              <li key={x.id} className="rounded-ds-md border border-line-default bg-surface-card p-4"><p className="text-base font-medium"><bdi>{x.company}</bdi> · <span className="tabular-nums" dir="ltr">{x.from} → {x.to}</span><Pill>{x.status}</Pill></p>
                <p className="text-sm text-ink-secondary tabular-nums">Sales {egp(x.gross)} · Commission {egp(x.commission)} · {x.netDue >= 0 ? `You owe ${egp(x.netDue)}` : `You are owed ${egp(-x.netDue)}`}{x.reference ? ` · Ref ${x.reference}` : ''}</p></li>))}</ul>)}
        </section>
      ) : null}
    </div>
  );
}

export function SellView({ trips, branches, notice, idempotencyKey }: { trips: SellableTrip[] | Failed; branches: Branch[]; notice: string | null; idempotencyKey: string }) {
  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-medium text-ink-primary">Sell a trip</h1>
      <Notice n={notice} />
      {'error' in trips ? <ErrorState title="Trips could not be loaded" description={trips.error} /> : trips.length === 0 ? (
        <EmptyState title="No trips to sell" description="Trips appear here once a company agreement is active and the company has scheduled trips on the agreed routes." />
      ) : branches.length === 0 ? (
        <EmptyState title="Add a branch first" description="Every sale is recorded for one of your branches." />
      ) : (
        <form action={createSaleAction} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-2">
          <input type="hidden" name="idempotencyKey" value={idempotencyKey} />
          <Field label="Trip"><Select name="tripId" required>{trips.map((t) => <option key={t.id} value={t.id}>{`${t.company} · ${t.from} → ${t.to} · ${when(t.departureAt)} · ${egp(t.price)} · ${t.freeSeats} free`}</option>)}</Select></Field>
          <Field label="Branch"><Select name="branchId" required>{branches.filter((b) => b.status === 'active').map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}</Select></Field>
          <Field label="Customer name"><Input name="customerName" required maxLength={120} /></Field>
          <Field label="Customer phone"><Input name="customerPhone" type="tel" dir="ltr" required maxLength={30} /></Field>
          <Field label="Seats"><Input name="seats" type="number" min={1} max={20} defaultValue={1} required /></Field>
          <Field label="Payment"><Select name="mode" defaultValue="cash"><option value="cash">Cash, collected by the branch</option><option value="prepaid">Prepaid wallet</option></Select></Field>
          <div className="sm:col-span-2"><Button type="submit">Send to the company</Button></div>
        </form>
      )}
    </div>
  );
}
