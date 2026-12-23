import { EmptyState, ErrorState } from '@/ds/feedback/States';
import { InlineAlert } from '@/ds/feedback/InlineAlert';
import { Button } from '@/ds/primitives/Button';
import { Input } from '@/ds/primitives/Input';
import { cancelRequestAction, recordCashAction, requestRefundAction } from '@/features/agents/portal/actions';
import { createSaleAction } from '@/features/agents/portal/actions';
import { Field } from '@/ds/primitives/Field';
import { Select } from '@/ds/primitives/Input';
import type { Lang } from '@/ds/format';
import { AGENT_TEXT, type AgentText } from '@/features/agents/portal/text';
import { TicketsPanel } from './TicketsPanel';
import type { Branch, RefundRequest, SaleRequest, SellableTrip, Settlement, Wallet } from '@/features/agents/portal/schema';

type Failed = { error: string };
const NOTICE_MAP: Record<string, { tone: 'success' | 'error'; key: 'done' | 'saleRule' | 'saleMissing' | 'saleError' }> = {
  saved: { tone: 'success', key: 'done' }, rule: { tone: 'error', key: 'saleRule' }, missing: { tone: 'error', key: 'saleMissing' }, error: { tone: 'error', key: 'saleError' },
};
const Notice = ({ n, t }: { n: string | null; t: AgentText }) => (n && NOTICE_MAP[n] ? <InlineAlert tone={NOTICE_MAP[n].tone}>{t.notice[NOTICE_MAP[n].key]}</InlineAlert> : null);
const egp = (n: number, t: AgentText) => `${n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} ${t.common.egp}`;
const when = (iso: string, lang: Lang) => new Date(iso).toLocaleString(lang === 'ar' ? 'ar-EG' : 'en-GB', { timeZone: 'Africa/Cairo', dateStyle: 'medium', timeStyle: 'short' });
const Pill = ({ children }: { children: string }) => <span className="ms-2 rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] font-normal text-ink-secondary">{children}</span>;

export function SalesView({ sales, refunds, canCancel, canCollect, notice, lang = 'en' }: { sales: SaleRequest[] | Failed; refunds: RefundRequest[]; canCancel: boolean; canCollect: boolean; notice: string | null; lang?: Lang }) {
  const T = AGENT_TEXT[lang];
  const t = T.sales;
  const open = new Map(refunds.filter((r) => r.status === 'requested').map((r) => [r.requestId, r]));
  const lastRefund = new Map(refunds.map((r) => [r.requestId, r]));
  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-medium text-ink-primary">{t.title}</h1>
      <Notice n={notice} t={T} />
      {'error' in sales ? <ErrorState title={t.loadFail} description={sales.error} /> : sales.length === 0 ? (
        <EmptyState title={t.none} description={t.noneBody} />
      ) : (
        <ul className="space-y-3">
          {sales.map((s) => {
            const rf = lastRefund.get(s.id);
            return (
              <li key={s.id} className="space-y-2 rounded-ds-md border border-line-default bg-surface-card p-4">
                <p className="text-base font-medium"><span dir="ltr">{s.reference}</span><Pill>{t.status[s.status] ?? s.status}</Pill><Pill>{s.mode === 'prepaid' ? t.prepaid : t.cash}</Pill></p>
                <p className="text-sm text-ink-secondary"><bdi>{s.customer}</bdi> · <bdi>{s.company}</bdi> · <bdi>{s.route}</bdi> · {when(s.departureAt, lang)} · {s.seats} {s.seats === 1 ? T.common.seat : T.common.seats} · <span className="tabular-nums">{egp(s.total, T)}</span></p>
                {s.status === 'approved_awaiting_payment' && s.holdExpiresAt ? <p className="text-sm text-ink-secondary">{t.heldUntil(when(s.holdExpiresAt, lang))}</p> : null}
                {s.status === 'confirmed' ? <TicketsPanel requestId={s.id} lang={lang} /> : null}
                {s.reason ? <p className="text-sm text-ink-secondary">{t.companyNote} <bdi>{s.reason}</bdi></p> : null}
                {rf ? <p className="text-sm text-ink-secondary">{t.refund(t.refundStatus[rf.status] ?? rf.status, egp(rf.policyAllowed, T), rf.windowHours)}{rf.decisionReason ? <> {t.companyNote} <bdi>{rf.decisionReason}</bdi></> : null}</p> : null}
                <div className="flex flex-wrap items-end gap-3">
                  {canCollect && s.mode === 'cash' && s.status === 'approved_awaiting_payment' ? (
                    <form action={recordCashAction} className="flex items-end gap-2"><input type="hidden" name="requestId" value={s.id} /><Input name="reference" placeholder={t.receipt} maxLength={120} aria-label={t.receipt} /><Button type="submit">{t.recordCash}</Button></form>
                  ) : null}
                  {canCancel && (s.status === 'pending_approval' || s.status === 'approved_awaiting_payment') ? (
                    <form action={cancelRequestAction}><input type="hidden" name="requestId" value={s.id} /><Button type="submit" variant="secondary">{t.cancelRequest}</Button></form>
                  ) : null}
                  {canCancel && s.status === 'confirmed' && !open.has(s.id) ? (
                    <form action={requestRefundAction} className="flex items-end gap-2"><input type="hidden" name="requestId" value={s.id} /><Input name="reason" placeholder={t.reason} maxLength={500} aria-label={t.refundReason} /><Button type="submit" variant="secondary">{t.requestRefund}</Button></form>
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

export function MoneyView({ wallets, settlements, lang = 'en' }: { wallets: Wallet[] | Failed | null; settlements: Settlement[] | Failed | null; lang?: Lang }) {
  const T = AGENT_TEXT[lang];
  const t = T.money;
  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-medium text-ink-primary">{t.title}</h1>
      {wallets ? (
        <section className="space-y-3"><h2 className="text-lg font-medium">{t.wallets}</h2>
          {'error' in wallets ? <ErrorState title={t.walletsFail} description={wallets.error} /> : wallets.length === 0 ? <EmptyState title={t.noWallet} description={t.noWalletBody} /> : (
            <ul className="space-y-3">{wallets.map((w) => (
              <li key={w.id} className="rounded-ds-md border border-line-default bg-surface-card p-4"><p className="text-base font-medium"><bdi>{w.company}</bdi>{w.status !== 'active' ? <Pill>{w.status}</Pill> : null}</p>
                <p className="text-sm text-ink-secondary tabular-nums">{t.avail(egp(w.available, T), egp(w.reserved, T))}</p></li>))}</ul>)}
        </section>
      ) : null}
      {settlements ? (
        <section className="space-y-3"><h2 className="text-lg font-medium">{t.settlements}</h2>
          {'error' in settlements ? <ErrorState title={t.settlementsFail} description={settlements.error} /> : settlements.length === 0 ? <EmptyState title={t.noSettle} description={t.noSettleBody} /> : (
            <ul className="space-y-3">{settlements.map((x) => (
              <li key={x.id} className="rounded-ds-md border border-line-default bg-surface-card p-4"><p className="text-base font-medium"><bdi>{x.company}</bdi> · <span className="tabular-nums" dir="ltr">{x.from} → {x.to}</span><Pill>{x.status}</Pill></p>
                <p className="text-sm text-ink-secondary tabular-nums">{t.line(egp(x.gross, T), egp(x.commission, T), x.netDue >= 0 ? t.owe(egp(x.netDue, T)) : t.owed(egp(-x.netDue, T)))}{x.reference ? ` · ${t.ref} ${x.reference}` : ''}</p></li>))}</ul>)}
        </section>
      ) : null}
    </div>
  );
}

export function SellView({ trips, branches, notice, idempotencyKey, lang = 'en' }: { trips: SellableTrip[] | Failed; branches: Branch[]; notice: string | null; idempotencyKey: string; lang?: Lang }) {
  const T = AGENT_TEXT[lang];
  const t = T.sell;
  return (
    <div className="space-y-4">
      <h1 className="text-2xl font-medium text-ink-primary">{t.title}</h1>
      <Notice n={notice} t={T} />
      {'error' in trips ? <ErrorState title={t.loadFail} description={trips.error} /> : trips.length === 0 ? (
        <EmptyState title={t.none} description={t.noneBody} />
      ) : branches.length === 0 ? (
        <EmptyState title={t.branchFirst} description={t.branchFirstBody} />
      ) : (
        <form action={createSaleAction} className="grid gap-3 rounded-ds-md border border-line-default bg-surface-card p-4 sm:grid-cols-2">
          <input type="hidden" name="idempotencyKey" value={idempotencyKey} />
          <Field label={t.trip}><Select name="tripId" required>{trips.map((x) => <option key={x.id} value={x.id}>{`${x.company} · ${x.from} → ${x.to} · ${when(x.departureAt, lang)} · ${egp(x.price, T)} · ${t.free(x.freeSeats)}`}</option>)}</Select></Field>
          <Field label={t.branch}><Select name="branchId" required>{branches.filter((b) => b.status === 'active').map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}</Select></Field>
          <Field label={t.name}><Input name="customerName" required maxLength={120} /></Field>
          <Field label={t.phone}><Input name="customerPhone" type="tel" dir="ltr" required maxLength={30} /></Field>
          <Field label={t.seats}><Input name="seats" type="number" min={1} max={20} defaultValue={1} required /></Field>
          <Field label={t.payment}><Select name="mode" defaultValue="cash"><option value="cash">{t.cashOpt}</option><option value="prepaid">{t.prepaidOpt}</option></Select></Field>
          <div className="sm:col-span-2"><Button type="submit">{t.send}</Button></div>
        </form>
      )}
    </div>
  );
}
