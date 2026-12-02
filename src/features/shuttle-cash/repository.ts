import { expectList } from '@/lib/db/query';
import { mapDbError } from '@/lib/db/map-error';
import type { TenantServiceContext } from '@/lib/service/context';
import type { CollectInput, UnpaidQuery, VoidPaymentInput } from './schema';
import { PAYMENT_SELECT, toDriverCash, toPaymentAnswer, toPaymentRow, toUnpaid, type DriverCash, type PaymentAnswer, type PaymentDbRow, type PaymentRow, type Unpaid } from './types';

export type ShuttleCashRepository = {
  collect(ctx: TenantServiceContext, i: CollectInput): Promise<PaymentAnswer>;
  collectLate(ctx: TenantServiceContext, i: CollectInput): Promise<PaymentAnswer>;
  voidPayment(ctx: TenantServiceContext, i: VoidPaymentInput): Promise<PaymentAnswer>;
  unpaid(ctx: TenantServiceContext, q: UnpaidQuery): Promise<Unpaid>;
  driverCash(ctx: TenantServiceContext, sessionId: string): Promise<DriverCash>;
  recentPayments(ctx: TenantServiceContext): Promise<PaymentRow[]>;
};

/** Every write is an RPC: the company comes from the booking / payment / session row inside the database, which checks the permission again. */
async function rpc<T>(ctx: TenantServiceContext, fn: string, args: Record<string, unknown>, map: (raw: unknown) => T): Promise<T> {
  const { data, error } = await ctx.db.rpc(fn, args as never);
  if (error) throw mapDbError(error);
  return map(data);
}

const PAYMENTS_LIMIT = 50; // shortcut: the office sees the last 50 ledger rows, upgrade to a per-day filter when a day has more

export const shuttleCashRepository: ShuttleCashRepository = {
  collect: (ctx, i) => rpc(ctx, 'shuttle_collect_payment', { p_booking_id: i.bookingId, p_amount: i.amount, p_method: i.method, p_key: i.key, p_override: i.override ?? false }, toPaymentAnswer),
  collectLate: (ctx, i) => rpc(ctx, 'shuttle_collect_late_payment', { p_booking_id: i.bookingId, p_amount: i.amount, p_method: i.method, p_key: i.key }, toPaymentAnswer),
  voidPayment: (ctx, i) => rpc(ctx, 'shuttle_void_payment', { p_payment_id: i.paymentId, p_reason: i.reason, p_key: i.key }, toPaymentAnswer),
  unpaid: (ctx, q) => rpc(ctx, 'shuttle_unpaid', { p_service_id: q.serviceId, p_date: q.date ?? null }, toUnpaid),
  driverCash: (ctx, sessionId) => rpc(ctx, 'shuttle_driver_cash', { p_session: sessionId }, toDriverCash),
  async recentPayments(ctx) {
    const res = await ctx.db.from('shuttle_payments').select(PAYMENT_SELECT).eq('company_id', ctx.companyId).order('collected_at', { ascending: false }).order('id').limit(PAYMENTS_LIMIT);
    return expectList<PaymentDbRow, PaymentRow>(res as never, toPaymentRow);
  },
};
