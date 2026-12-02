import { expectList } from '@/lib/db/query';
import { mapDbError } from '@/lib/db/map-error';
import type { TenantServiceContext } from '@/lib/service/context';
import type { HaltInput, MoveBookingInput, ReplaceDriverInput, ReplaceVehicleInput } from './schema';
import { ASSIGNMENT_SELECT, toDriverSwap, toHalt, toMove, toSwap, type AssignmentDbRow, type AssignmentRow, type DriverSwapAnswer, type HaltAnswer, type MoveAnswer, type SwapAnswer } from './types';

export type ShuttleAssignRepository = {
  replaceDriver(ctx: TenantServiceContext, i: ReplaceDriverInput): Promise<DriverSwapAnswer>;
  replaceVehicle(ctx: TenantServiceContext, i: ReplaceVehicleInput): Promise<SwapAnswer>;
  halt(ctx: TenantServiceContext, i: HaltInput): Promise<HaltAnswer>;
  resume(ctx: TenantServiceContext, i: ReplaceVehicleInput): Promise<SwapAnswer>;
  moveBooking(ctx: TenantServiceContext, i: MoveBookingInput): Promise<MoveAnswer>;
  haltedSessionIds(ctx: TenantServiceContext, sessionIds: string[]): Promise<string[]>;
  history(ctx: TenantServiceContext, sessionIds: string[]): Promise<AssignmentRow[]>;
};

/** Every write is an RPC: the company comes from the session / booking row inside the database, which checks the permission again. */
async function rpc<T>(ctx: TenantServiceContext, fn: string, args: Record<string, unknown>, map: (raw: unknown) => T): Promise<T> {
  const { data, error } = await ctx.db.rpc(fn, args as never);
  if (error) throw mapDbError(error);
  return map(data);
}

const HISTORY_LIMIT = 500;

export const shuttleAssignRepository: ShuttleAssignRepository = {
  replaceDriver: (ctx, i) => rpc(ctx, 'shuttle_replace_driver', { p_session: i.sessionId, p_new_driver: i.newDriverId, p_reason: i.reason, p_key: i.key }, toDriverSwap),
  replaceVehicle: (ctx, i) => rpc(ctx, 'shuttle_replace_vehicle', { p_session: i.sessionId, p_new_bus: i.newBusId, p_reason: i.reason, p_key: i.key }, toSwap),
  halt: (ctx, i) => rpc(ctx, 'shuttle_emergency_halt', { p_session: i.sessionId, p_reason: i.reason, p_key: i.key }, toHalt),
  resume: (ctx, i) => rpc(ctx, 'shuttle_resume_after_halt', { p_session: i.sessionId, p_new_bus: i.newBusId, p_reason: i.reason, p_key: i.key }, toSwap),
  moveBooking: (ctx, i) => rpc(ctx, 'shuttle_move_booking', { p_booking: i.bookingId, p_to_run: i.toRunId, p_reason: i.reason, p_key: i.key }, toMove),

  /** Which of these sessions were halted on the road (the overview does not carry that flag). Same tenant select policy as every shuttle table. */
  async haltedSessionIds(ctx, sessionIds) {
    if (sessionIds.length === 0) return [];
    const res = await ctx.db.from('shuttle_vehicle_sessions').select('id').eq('company_id', ctx.companyId).eq('state', 'out_of_service').eq('out_of_service_from', 'halted').in('id', sessionIds).limit(200);
    return expectList<{ id: string }, string>(res as never, (r) => r.id);
  },

  /** Assignment history of the given sessions, oldest first. Plate and driver names are looked up with the same select policies; when a name cannot be read the row shows a dash. */
  async history(ctx, sessionIds) {
    if (sessionIds.length === 0) return [];
    const res = await ctx.db.from('shuttle_assignments').select(ASSIGNMENT_SELECT).eq('company_id', ctx.companyId).in('session_id', sessionIds).order('effective_from').order('id').limit(HISTORY_LIMIT);
    const rows = expectList<AssignmentDbRow, AssignmentDbRow>(res as never, (r) => r);
    const busIds = [...new Set(rows.map((r) => r.vehicle_id))];
    const driverIds = [...new Set(rows.map((r) => r.driver_id))];
    const [buses, drivers] = await Promise.all([
      busIds.length ? ctx.db.from('buses').select('id, plate_number').eq('company_id', ctx.companyId).in('id', busIds).limit(200) : Promise.resolve({ data: [], error: null }),
      driverIds.length ? ctx.db.from('drivers').select('id, full_name').eq('company_id', ctx.companyId).in('id', driverIds).limit(200) : Promise.resolve({ data: [], error: null }),
    ]);
    const plate = new Map(((buses.data ?? []) as unknown as { id: string; plate_number: string }[]).map((b) => [b.id, b.plate_number]));
    const name = new Map(((drivers.data ?? []) as unknown as { id: string; full_name: string }[]).map((d) => [d.id, d.full_name]));
    return rows.map((r) => ({ id: r.id, sessionId: r.session_id, plate: plate.get(r.vehicle_id) ?? '—', driverName: name.get(r.driver_id) ?? '—', from: r.effective_from, to: r.effective_to, reason: r.reason }));
  },
};
