import { z } from 'zod';
import { idSchema } from '@/lib/validation/common';

const text = (max: number) => z.string().trim().max(max).optional().transform((v) => (v ? v : undefined));

export const createAgentSchema = z.strictObject({
  name: z.string().trim().min(1).max(120),
  ownerEmail: z.string().trim().toLowerCase().email().max(200),
  legalName: text(200), phone: text(30), email: text(200), businessType: text(60), taxNumber: text(40),
});
export type CreateAgentInput = z.output<typeof createAgentSchema>;

export const AGENT_STATUSES = ['pending', 'active', 'suspended', 'terminated'] as const;
export type AgentStatus = (typeof AGENT_STATUSES)[number];
export const setAgentStatusSchema = z.strictObject({
  status: z.enum(['active', 'suspended', 'terminated']),
  reason: text(500),
});
export type SetAgentStatusInput = z.output<typeof setAgentStatusSchema>;
export { idSchema };

export type AgentRow = { id: string; name: string; status: AgentStatus; phone: string | null; createdAt: string; ownerEmail: string | null; staffCount: number };

/** Raw rows from the embedded select (agents + agent_users + profiles). Lenient on what we do not show. */
export const agentRawSchema = z.array(z.object({
  id: z.string(), name: z.string(), status: z.enum(AGENT_STATUSES), phone: z.string().nullable(), created_at: z.string(),
  agent_users: z.array(z.object({ role: z.string(), status: z.string(), profiles: z.object({ email: z.string() }).nullable() })),
}));
export const toAgentRows = (raw: z.output<typeof agentRawSchema>): AgentRow[] => raw.map((a) => ({
  id: a.id, name: a.name, status: a.status, phone: a.phone, createdAt: a.created_at,
  ownerEmail: a.agent_users.find((u) => u.role === 'owner' && u.status === 'active')?.profiles?.email ?? null,
  staffCount: a.agent_users.filter((u) => u.status === 'active').length,
}));
