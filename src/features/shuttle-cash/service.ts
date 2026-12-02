import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { parseInput } from '@/lib/errors';
import { requireAnyPermission, requirePermission } from '@/lib/service/authorize';
import type { TenantServiceContext } from '@/lib/service/context';
import { idSchema } from '@/lib/validation/common';
import { shuttleCashRepository, type ShuttleCashRepository } from './repository';
import { collectSchema, unpaidQuerySchema, voidPaymentSchema } from './schema';
import type { DriverCash, PaymentAnswer, PaymentRow, Unpaid } from './types';

/**
 * Permission matrix (first gate only; the database checks again, and for a driver also that the booking is on THIS driver's run):
 *   collect       : shuttle.cash (office) or shuttle.drive (the bus driver)
 *   void          : shuttle.config only (a manager decision, never the driver's)
 *   unpaid, ledger: shuttle.cash
 *   driver's list : shuttle.drive or shuttle.operate
 * Order in every method: authorize -> validate -> repository.
 */
const COLLECT = [PERMISSIONS.shuttleCash, PERMISSIONS.shuttleDrive] as const;
const BUS = [PERMISSIONS.shuttleOperate, PERMISSIONS.shuttleDrive] as const;

export function makeShuttleCashService(repo: ShuttleCashRepository) {
  return {
    async collect(ctx: TenantServiceContext, input: unknown): Promise<PaymentAnswer> {
      requireAnyPermission(ctx, COLLECT);
      const i = parseInput(collectSchema, input);
      if (i.override) requirePermission(ctx, PERMISSIONS.shuttleConfig); // over-collection is a manager's call (the database enforces it too)
      return repo.collect(ctx, i);
    },
    /** A payment for a ride of an already reconciled day: office only (shuttle.cash), never the driver, no override. */
    async collectLate(ctx: TenantServiceContext, input: unknown): Promise<PaymentAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleCash);
      const i = parseInput(collectSchema, input);
      if (i.override) requirePermission(ctx, PERMISSIONS.shuttleConfig);
      return repo.collectLate(ctx, { ...i, override: undefined });
    },
    async voidPayment(ctx: TenantServiceContext, input: unknown): Promise<PaymentAnswer> {
      requirePermission(ctx, PERMISSIONS.shuttleConfig);
      return repo.voidPayment(ctx, parseInput(voidPaymentSchema, input));
    },
    async unpaid(ctx: TenantServiceContext, input: unknown): Promise<Unpaid> {
      requirePermission(ctx, PERMISSIONS.shuttleCash);
      return repo.unpaid(ctx, parseInput(unpaidQuerySchema, input));
    },
    async recentPayments(ctx: TenantServiceContext): Promise<PaymentRow[]> {
      requirePermission(ctx, PERMISSIONS.shuttleCash);
      return repo.recentPayments(ctx);
    },
    async driverCash(ctx: TenantServiceContext, rawSessionId: unknown): Promise<DriverCash> {
      requireAnyPermission(ctx, BUS);
      return repo.driverCash(ctx, parseInput(idSchema, rawSessionId));
    },
  };
}

export const shuttleCashService = makeShuttleCashService(shuttleCashRepository);
