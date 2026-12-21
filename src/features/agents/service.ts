import { ROLE_SETS } from '@/features/platform/permissions';
import { parseInput } from '@/lib/errors';
import { requirePlatformAccess } from '@/lib/service/authorize';
import type { PlatformServiceContext } from '@/lib/service/context';
import { agentRepository, type AgentRepository } from './repository';
import { createAgentSchema, idSchema, setAgentStatusSchema } from './schema';

/** MALAKY side of agents. Reading: any platform role. Writing: super_admin only, here AND in Postgres. Order: authorize -> validate -> repository. */
export function makeAgentService(repo: AgentRepository) {
  return {
    async list(ctx: PlatformServiceContext) { requirePlatformAccess(ctx); return repo.list(ctx); },
    async create(ctx: PlatformServiceContext, input: unknown) { requirePlatformAccess(ctx, ROLE_SETS.superAdminOnly); return repo.create(ctx, parseInput(createAgentSchema, input)); },
    async setStatus(ctx: PlatformServiceContext, rawId: unknown, input: unknown) {
      requirePlatformAccess(ctx, ROLE_SETS.superAdminOnly);
      return repo.setStatus(ctx, parseInput(idSchema, rawId), parseInput(setAgentStatusSchema, input));
    },
  };
}
export type AgentService = ReturnType<typeof makeAgentService>;
export const agentService = makeAgentService(agentRepository);
