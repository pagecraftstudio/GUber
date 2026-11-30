import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { parseInput } from '@/lib/errors';
import { requireAnyPermission, requirePermission } from '@/lib/service/authorize';
import type { TenantServiceContext } from '@/lib/service/context';
import { idSchema } from '@/lib/validation/common';
import { arriveSchema, sessionActionSchema, walkInSchema } from '@/features/shuttle/schema';
import type { ActionResult, WalkInResult } from '@/features/shuttle/types';
import { shuttleDriverRepository, type ShuttleDriverRepository } from './repository';
import { alightSchema, boardTicketSchema, boardWalkInSchema, closeAboardSchema, identitySchema, voidBoardingSchema } from './schema';
import type { AlightAnswer, BoardAnswer, CloseAboardAnswer, DriverSession, IdentityCard, Manifest, VoidAnswer } from './types';

/**
 * Permission matrix, centralised here. Order in every method: authorize -> validate -> repository. This is the first gate only: the database checks the
 * permission again AND that the caller is the driver of THIS session (is_my_shuttle_driver), so a driver of another bus is refused there.
 *   drive or operate : run the leg, board, walk-in, alight, identity check
 *   drive only       : "my sessions" (the discovery RPC answers only for the assigned driver)
 *   read or drive    : manifest
 *   operate only     : close aboard, void a boarding (a manager decision, never the driver's)
 */
const RUN = [PERMISSIONS.shuttleOperate, PERMISSIONS.shuttleDrive] as const;
const SEE = [PERMISSIONS.shuttleRead, PERMISSIONS.shuttleDrive] as const;

export function makeShuttleDriverService(repo: ShuttleDriverRepository) {
  return {
    async mySessions(ctx: TenantServiceContext): Promise<DriverSession[]> {
      requirePermission(ctx, PERMISSIONS.shuttleDrive);
      return repo.mySessions(ctx);
    },
    async manifest(ctx: TenantServiceContext, rawSessionId: unknown): Promise<Manifest> {
      requireAnyPermission(ctx, SEE);
      return repo.manifest(ctx, parseInput(idSchema, rawSessionId));
    },
    async openLoading(ctx: TenantServiceContext, input: unknown): Promise<ActionResult> {
      requireAnyPermission(ctx, RUN);
      return repo.openLoading(ctx, parseInput(sessionActionSchema, input));
    },
    async closeLoading(ctx: TenantServiceContext, input: unknown): Promise<ActionResult> {
      requireAnyPermission(ctx, RUN);
      return repo.closeLoading(ctx, parseInput(sessionActionSchema, input));
    },
    async depart(ctx: TenantServiceContext, input: unknown): Promise<ActionResult> {
      requireAnyPermission(ctx, RUN);
      return repo.depart(ctx, parseInput(sessionActionSchema, input));
    },
    async arrive(ctx: TenantServiceContext, input: unknown): Promise<ActionResult> {
      requireAnyPermission(ctx, RUN);
      return repo.arrive(ctx, parseInput(arriveSchema, input));
    },
    async boardTicket(ctx: TenantServiceContext, input: unknown): Promise<BoardAnswer> {
      requireAnyPermission(ctx, RUN);
      return repo.boardTicket(ctx, parseInput(boardTicketSchema, input));
    },
    async boardWalkIn(ctx: TenantServiceContext, input: unknown): Promise<BoardAnswer> {
      requireAnyPermission(ctx, RUN);
      return repo.boardWalkIn(ctx, parseInput(boardWalkInSchema, input));
    },
    async addWalkIn(ctx: TenantServiceContext, input: unknown): Promise<WalkInResult> {
      requireAnyPermission(ctx, RUN);
      return repo.addWalkIn(ctx, parseInput(walkInSchema, input));
    },
    async alight(ctx: TenantServiceContext, input: unknown): Promise<AlightAnswer> {
      requireAnyPermission(ctx, RUN);
      return repo.alight(ctx, parseInput(alightSchema, input));
    },
    async identity(ctx: TenantServiceContext, input: unknown): Promise<IdentityCard> {
      requireAnyPermission(ctx, RUN);
      return repo.identity(ctx, parseInput(identitySchema, input));
    },
    async closeAboard(ctx: TenantServiceContext, input: unknown): Promise<CloseAboardAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleOperate);
      return repo.closeAboard(ctx, parseInput(closeAboardSchema, input));
    },
    async voidBoarding(ctx: TenantServiceContext, input: unknown): Promise<VoidAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleOperate);
      return repo.voidBoarding(ctx, parseInput(voidBoardingSchema, input));
    },
  };
}

export const shuttleDriverService = makeShuttleDriverService(shuttleDriverRepository);
