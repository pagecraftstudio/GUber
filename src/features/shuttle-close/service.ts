import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { parseInput } from '@/lib/errors';
import { requirePermission } from '@/lib/service/authorize';
import type { TenantServiceContext } from '@/lib/service/context';
import { shuttleCloseRepository, type ShuttleCloseRepository } from './repository';
import { dayIdSchema, reconcileSchema } from './schema';
import type { Attention, CloseAnswer, DayLedger, ReconcileAnswer } from './types';

/** ledger: shuttle.read (the cash part also needs shuttle.cash, decided in the database) | close: shuttle.operate | reconcile: shuttle.config (a manager's call). authorize -> validate -> repository. */
export function makeShuttleCloseService(repo: ShuttleCloseRepository) {
  return {
    async ledger(ctx: TenantServiceContext, dayId: unknown): Promise<DayLedger> {
      requirePermission(ctx, PERMISSIONS.shuttleRead);
      return repo.ledger(ctx, parseInput(dayIdSchema, dayId));
    },
    async attention(ctx: TenantServiceContext, dayId: unknown): Promise<Attention> {
      requirePermission(ctx, PERMISSIONS.shuttleRead);
      return repo.attention(ctx, parseInput(dayIdSchema, dayId));
    },
    async close(ctx: TenantServiceContext, dayId: unknown): Promise<CloseAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleOperate);
      return repo.close(ctx, parseInput(dayIdSchema, dayId));
    },
    async reconcile(ctx: TenantServiceContext, input: unknown): Promise<ReconcileAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleConfig);
      return repo.reconcile(ctx, parseInput(reconcileSchema, input));
    },
  };
}

export const shuttleCloseService = makeShuttleCloseService(shuttleCloseRepository);
