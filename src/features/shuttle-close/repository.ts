import { mapDbError } from '@/lib/db/map-error';
import type { TenantServiceContext } from '@/lib/service/context';
import type { ReconcileInput } from './schema';
import { toCloseAnswer, toDayLedger, toReconcileAnswer, type CloseAnswer, type DayLedger, type ReconcileAnswer } from './types';

export type ShuttleCloseRepository = {
  ledger(ctx: TenantServiceContext, dayId: string): Promise<DayLedger>;
  close(ctx: TenantServiceContext, dayId: string): Promise<CloseAnswer>;
  reconcile(ctx: TenantServiceContext, i: ReconcileInput): Promise<ReconcileAnswer>;
};

/** Every call is an RPC: the company comes from the day row inside the database, which checks the permission again. */
async function rpc<T>(ctx: TenantServiceContext, fn: string, args: Record<string, unknown>, map: (raw: unknown) => T): Promise<T> {
  const { data, error } = await ctx.db.rpc(fn, args as never);
  if (error) throw mapDbError(error);
  return map(data);
}

export const shuttleCloseRepository: ShuttleCloseRepository = {
  ledger: (ctx, dayId) => rpc(ctx, 'shuttle_day_ledger', { p_day_id: dayId }, toDayLedger),
  close: (ctx, dayId) => rpc(ctx, 'shuttle_close_day', { p_day_id: dayId }, toCloseAnswer),
  reconcile: (ctx, i) => rpc(ctx, 'shuttle_reconcile_day', { p_day_id: i.dayId, p_declared: i.declared.map((d) => ({ collector_id: d.collectorId, method: d.method, amount: d.amount })), p_note: i.note ?? null }, toReconcileAnswer),
};
