import { parseInput } from '@/lib/errors';
import { requireAgentPermission, type AgentServiceContext } from './context';
import { agentPortalRepository, type AgentPortalRepository } from './repository';
import { addUserSchema, saveBranchSchema, setUserBranchesSchema, setUserSchema } from './schema';

/** Agent side. Order: permission (UX copy of the database rule) -> validate -> repository. Postgres checks the permission and the agent again. */
export function makeAgentPortalService(repo: AgentPortalRepository) {
  return {
    async branches(ctx: AgentServiceContext) { return repo.branches(ctx); },
    async agreements(ctx: AgentServiceContext) { return repo.agreements(ctx); },
    async team(ctx: AgentServiceContext) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.team(ctx); },
    async saveBranch(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.branches.manage'); return repo.saveBranch(ctx, parseInput(saveBranchSchema, input)); },
    async addUser(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.addUser(ctx, parseInput(addUserSchema, input)); },
    async setUser(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.setUser(ctx, parseInput(setUserSchema, input)); },
    async setUserBranches(ctx: AgentServiceContext, input: unknown) { requireAgentPermission(ctx, 'agent.users.manage'); return repo.setUserBranches(ctx, parseInput(setUserBranchesSchema, input)); },
  };
}
export const agentPortalService = makeAgentPortalService(agentPortalRepository);
