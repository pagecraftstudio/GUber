import { parseInput } from '@/lib/errors';
import { idSchema } from '@/lib/validation/common';
import { requireAgentPermission, type AgentServiceContext } from './context';
import { agentPortalRepository, type AgentPortalRepository } from './repository';
import { addUserSchema, createSaleSchema, requestIdSchema, saveBranchSchema, setUserBranchesSchema, setUserSchema } from './schema';

/** Agent side. Order: permission (UX copy of the database rule) -> validate -> repository. Postgres checks the permission and the agent again. */
export function makeAgentPortalService(repo: AgentPortalRepository) {
  return {
    async branches(ctx: AgentServiceContext) { return repo.branches(ctx); },
    async agreements(ctx: AgentServiceContext) { return repo.agreements(ctx); },
    async sellableTrips(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.bookings.create'); return repo.sellableTrips(ctx); },
    async createSale(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.bookings.create'); return repo.createSale(ctx, parseInput(createSaleSchema, input)); },
    async tickets(ctx: AgentServiceContext, requestId: unknown) { requireAgentPermission(ctx, 'agent.bookings.read'); return repo.tickets(ctx, parseInput(idSchema, requestId)); },
    async sales(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.bookings.read'); return repo.sales(ctx); },
    async refunds(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.bookings.read'); return repo.refunds(ctx); },
    async wallets(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.wallet.read'); return repo.wallets(ctx); },
    async settlements(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.settlements.read'); return repo.settlements(ctx); },
    async cancelRequest(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.bookings.cancel'); const i = parseInput(requestIdSchema, input); return repo.cancelRequest(ctx, i.requestId, i.reason); },
    async recordCash(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.collections.create'); const i = parseInput(requestIdSchema, input); return repo.recordCash(ctx, i.requestId, i.reference); },
    async requestRefund(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.bookings.cancel'); const i = parseInput(requestIdSchema, input); return repo.requestRefund(ctx, i.requestId, i.reason); },
    async team(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.team(ctx); },
    async saveBranch(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.branches.manage'); return repo.saveBranch(ctx, parseInput(saveBranchSchema, input)); },
    async addUser(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.addUser(ctx, parseInput(addUserSchema, input)); },
    async setUser(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.setUser(ctx, parseInput(setUserSchema, input)); },
    async setUserBranches(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.setUserBranches(ctx, parseInput(setUserBranchesSchema, input)); },
  };
}
export const agentPortalService = makeAgentPortalService(agentPortalRepository);
