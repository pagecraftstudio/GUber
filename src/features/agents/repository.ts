import { mapDbError } from '@/lib/db/map-error';
import { AppError } from '@/lib/errors';
import type { PlatformServiceContext } from '@/lib/service/context';
import { agentRawSchema, toAgentRows, type AgentRow, type CreateAgentInput, type SetAgentStatusInput } from './schema';

/** Reads are RLS selects (platform staff only see agents through platform_select); every write is a SECURITY DEFINER RPC (migration 0128). */
export type AgentRepository = {
  list(ctx: PlatformServiceContext): Promise<AgentRow[]>;
  create(ctx: PlatformServiceContext, i: CreateAgentInput): Promise<{ agentId: string }>;
  setStatus(ctx: PlatformServiceContext, agentId: string, i: SetAgentStatusInput): Promise<void>;
};

export const agentRepository: AgentRepository = {
  async list(ctx) {
    const res = await ctx.db.from('agents').select('id, name, status, phone, created_at, agent_users(role, status, profiles(email))').order('created_at', { ascending: false }).limit(200);
    if (res.error) throw mapDbError(res.error);
    const parsed = agentRawSchema.safeParse(res.data);
    if (!parsed.success) throw new AppError('internal', { cause: parsed.error });
    return toAgentRows(parsed.data);
  },
  async create(ctx, i) {
    const res = await ctx.db.rpc('admin_create_agent', {
      p_name: i.name, p_owner_email: i.ownerEmail, p_legal_name: i.legalName ?? null, p_phone: i.phone ?? null, p_email: i.email ?? null,
      p_business_type: i.businessType ?? null, p_tax_number: i.taxNumber ?? null,
    });
    if (res.error) throw mapDbError(res.error);
    if (typeof res.data !== 'string') throw new AppError('internal');
    return { agentId: res.data };
  },
  async setStatus(ctx, agentId, i) {
    const res = await ctx.db.rpc('admin_set_agent_status', { p_agent: agentId, p_status: i.status, p_reason: i.reason ?? null });
    if (res.error) throw mapDbError(res.error);
  },
};
