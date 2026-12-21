import { z } from 'zod';
import { idSchema } from '@/lib/validation/common';

const text = (max: number) => z.string().trim().max(max).optional().transform((v) => (v ? v : undefined));
export const AGENT_ROLES = ['owner', 'manager', 'sales_agent', 'accountant'] as const;
export type AgentRole = (typeof AGENT_ROLES)[number];

export const saveBranchSchema = z.strictObject({
  branchId: idSchema.optional(), name: z.string().trim().min(1).max(120), address: text(300), city: text(80), governorate: text(80), phone: text(30),
  status: z.enum(['active', 'inactive']).default('active'),
});
export const addUserSchema = z.strictObject({ email: z.string().trim().toLowerCase().email().max(200), role: z.enum(AGENT_ROLES) });
export const setUserSchema = z.strictObject({ agentUserId: idSchema, role: z.enum(AGENT_ROLES), status: z.enum(['active', 'disabled']) });
export const setUserBranchesSchema = z.strictObject({ agentUserId: idSchema, branchIds: z.array(idSchema).max(200) });

export type Branch = { id: string; name: string; address: string | null; city: string | null; governorate: string | null; phone: string | null; status: 'active' | 'inactive' };
export type TeamMember = { id: string; email: string; fullName: string; role: AgentRole; status: 'active' | 'disabled'; branchIds: string[] };

export const branchRawSchema = z.array(z.object({ id: z.string(), name: z.string(), address: z.string().nullable(), city: z.string().nullable(), governorate: z.string().nullable(), phone: z.string().nullable(), status: z.enum(['active', 'inactive']) }));
export const teamRawSchema = z.array(z.object({
  id: z.string(), email: z.string(), full_name: z.string(), role: z.enum(AGENT_ROLES), status: z.enum(['active', 'disabled']), branch_ids: z.array(z.string()),
}));

export type AgentAgreement = { id: string; companyName: string; status: string; rate: number; modes: string[]; cycle: string; routeCount: number };
export const agreementRawSchema = z.array(z.object({
  id: z.string(), company_name: z.string(), status: z.string(), commission_rate: z.coerce.number(), payment_modes: z.array(z.string()), settlement_cycle: z.string(), route_count: z.number(),
}));
