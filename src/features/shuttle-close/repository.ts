import { mapDbError } from '@/lib/db/map-error';
import type { TenantServiceContext } from '@/lib/service/context';
import type { ReconcileInput } from './schema';
import type { Attention } from './types';
import { toCloseAnswer, toDayLedger, toReconcileAnswer, type CloseAnswer, type DayLedger, type ReconcileAnswer } from './types';

export type ShuttleCloseRepository = {
  ledger(ctx: TenantServiceContext, dayId: string): Promise<DayLedger>;
  close(ctx: TenantServiceContext, dayId: string): Promise<CloseAnswer>;
  reconcile(ctx: TenantServiceContext, i: ReconcileInput): Promise<ReconcileAnswer>;
  attention(ctx: TenantServiceContext, dayId: string): Promise<Attention>;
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
  /** shortcut: reads at most 200 sessions of the day, upgrade to an RPC when a day has more buses. */
  async attention(ctx, dayId) {
    const sessions = await ctx.db.from('shuttle_vehicle_sessions').select('id, state, out_of_service_from').eq('company_id', ctx.companyId).eq('day_id', dayId).limit(200);
    if (sessions.error) throw mapDbError(sessions.error);
    const rows = sessions.data ?? [];
    const ids = rows.map((r) => r.id as string);
    const halted = rows.filter((r) => r.state === 'out_of_service' && r.out_of_service_from === 'halted').length;
    const [legs, reqs] = await Promise.all([
      ids.length ? ctx.db.from('shuttle_legs').select('id', { count: 'exact', head: true }).eq('company_id', ctx.companyId).eq('status', 'in_transit').not('overdue_flagged_at', 'is', null).in('session_id', ids) : Promise.resolve({ count: 0, error: null }),
      ctx.db.from('shuttle_bookings').select('id', { count: 'exact', head: true }).eq('company_id', ctx.companyId).eq('day_id', dayId).eq('status', 'requested'),
    ]);
    if (legs.error) throw mapDbError(legs.error);
    if (reqs.error) throw mapDbError(reqs.error);
    return { halted, overdueLegs: legs.count ?? 0, requestsWaiting: reqs.count ?? 0 };
  },
};
