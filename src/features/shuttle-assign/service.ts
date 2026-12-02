import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { parseInput } from '@/lib/errors';
import { requirePermission } from '@/lib/service/authorize';
import type { TenantServiceContext } from '@/lib/service/context';
import { shuttleAssignRepository, type ShuttleAssignRepository } from './repository';
import { haltSchema, historyQuerySchema, moveBookingSchema, replaceDriverSchema, replaceVehicleSchema } from './schema';
import type { AssignmentRow, DriverSwapAnswer, HaltAnswer, MoveAnswer, SwapAnswer } from './types';

/**
 * Permission matrix (first gate only; the database checks again):
 *   replace driver / replace vehicle at a station : shuttle.assign (owner, manager, operations)
 *   emergency halt / resume on a replacement bus  : shuttle.config (owner, manager)
 *   move a booking to another run                 : shuttle.confirm
 *   reads (history, halted flag)                  : shuttle.read
 * Order in every method: authorize -> validate -> repository.
 */
export function makeShuttleAssignService(repo: ShuttleAssignRepository) {
  return {
    async replaceDriver(ctx: TenantServiceContext, input: unknown): Promise<DriverSwapAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleAssign);
      return repo.replaceDriver(ctx, parseInput(replaceDriverSchema, input));
    },
    async replaceVehicle(ctx: TenantServiceContext, input: unknown): Promise<SwapAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleAssign);
      return repo.replaceVehicle(ctx, parseInput(replaceVehicleSchema, input));
    },
    async halt(ctx: TenantServiceContext, input: unknown): Promise<HaltAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleConfig);
      return repo.halt(ctx, parseInput(haltSchema, input));
    },
    async resume(ctx: TenantServiceContext, input: unknown): Promise<SwapAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleConfig);
      return repo.resume(ctx, parseInput(replaceVehicleSchema, input));
    },
    async moveBooking(ctx: TenantServiceContext, input: unknown): Promise<MoveAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleConfirm);
      return repo.moveBooking(ctx, parseInput(moveBookingSchema, input));
    },
    async haltedSessionIds(ctx: TenantServiceContext, rawIds: unknown): Promise<string[]> {
      requirePermission(ctx, PERMISSIONS.shuttleRead);
      return repo.haltedSessionIds(ctx, parseInput(historyQuerySchema, rawIds));
    },
    async history(ctx: TenantServiceContext, rawIds: unknown): Promise<AssignmentRow[]> {
      requirePermission(ctx, PERMISSIONS.shuttleRead);
      return repo.history(ctx, parseInput(historyQuerySchema, rawIds));
    },
  };
}

export const shuttleAssignService = makeShuttleAssignService(shuttleAssignRepository);
