import { mapDbError } from '@/lib/db/map-error';
import { AppError } from '@/lib/errors';
import type { AgentServiceContext } from './context';
import { branchRawSchema, teamRawSchema, type Branch, type TeamMember } from './schema';
import type { z } from 'zod';
import type { addUserSchema, saveBranchSchema, setUserBranchesSchema, setUserSchema } from './schema';

/** Reads are RLS selects scoped to the caller's agent; every write is a SECURITY DEFINER RPC (0128) that takes the agent from the context, never from input. */
export type AgentPortalRepository = {
  branches(ctx: AgentServiceContext): Promise<Branch[]>;
  team(ctx: AgentServiceContext): Promise<TeamMember[]>;
  saveBranch(ctx: AgentServiceContext, i: z.output<typeof saveBranchSchema>): Promise<string>;
  addUser(ctx: AgentServiceContext, i: z.output<typeof addUserSchema>): Promise<void>;
  setUser(ctx: AgentServiceContext, i: z.output<typeof setUserSchema>): Promise<void>;
  setUserBranches(ctx: AgentServiceContext, i: z.output<typeof setUserBranchesSchema>): Promise<void>;
};
const fail = (e: { message: string; code?: string } | null) => { if (e) throw mapDbError(e as never); };

export const agentPortalRepository: AgentPortalRepository = {
  async branches(ctx) {
    const r = await ctx.db.from('agent_branches').select('id, name, address, city, governorate, phone, status').eq('agent_id', ctx.agentId).order('name');
    fail(r.error);
    const p = branchRawSchema.safeParse(r.data);
    if (!p.success) throw new AppError('internal', { cause: p.error });
    return p.data;
  },
  async team(ctx) {
    const r = await ctx.db.rpc('agent_team', { p_agent: ctx.agentId });   // profiles is not readable by an agent owner, so a definer function returns the fields the page needs
    fail(r.error);
    const p = teamRawSchema.safeParse(r.data);
    if (!p.success) throw new AppError('internal', { cause: p.error });
    return p.data.map((u) => ({ id: u.id, email: u.email, fullName: u.full_name, role: u.role, status: u.status, branchIds: u.branch_ids }));
  },
  async saveBranch(ctx, i) {
    const r = await ctx.db.rpc('agent_save_branch', { p_agent: ctx.agentId, p_branch: i.branchId ?? null, p_name: i.name, p_address: i.address ?? null, p_city: i.city ?? null, p_governorate: i.governorate ?? null, p_phone: i.phone ?? null, p_status: i.status });
    fail(r.error);
    if (typeof r.data !== 'string') throw new AppError('internal');
    return r.data;
  },
  async addUser(ctx, i) { fail((await ctx.db.rpc('agent_add_user', { p_agent: ctx.agentId, p_email: i.email, p_role: i.role })).error); },
  async setUser(ctx, i) { fail((await ctx.db.rpc('agent_set_user', { p_agent: ctx.agentId, p_agent_user: i.agentUserId, p_role: i.role, p_status: i.status })).error); },
  async setUserBranches(ctx, i) { fail((await ctx.db.rpc('agent_set_user_branches', { p_agent: ctx.agentId, p_agent_user: i.agentUserId, p_branch_ids: i.branchIds })).error); },
};
