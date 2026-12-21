import type { SupabaseClient } from '@supabase/supabase-js';
import { z } from 'zod';
import { AppError } from '@/lib/errors';

/**
 * What every agent-side call receives. `agentId` comes from agent_me() (the database derives it from auth.uid()), NEVER from request input.
 * `permissions` is only used to hide what the person cannot do; every RPC checks the permission again in Postgres.
 */
export type AgentServiceContext = {
  readonly db: SupabaseClient;
  readonly agentId: string;
  readonly agentName: string;
  readonly role: string;
  readonly permissions: ReadonlySet<string>;
};

export const agentMeSchema = z.array(z.object({ agent_id: z.string(), name: z.string(), role: z.string(), permissions: z.array(z.string()) }));

/** shortcut: a person in several agents gets the first one, add an agent switcher when the first person has two. */
export function toAgentContext(db: SupabaseClient, raw: unknown): AgentServiceContext | null {
  const parsed = agentMeSchema.safeParse(raw);
  if (!parsed.success) throw new AppError('internal', { cause: parsed.error });
  const a = parsed.data[0];
  return a ? { db, agentId: a.agent_id, agentName: a.name, role: a.role, permissions: new Set(a.permissions) } : null;
}

export function requireAgentPermission(ctx: AgentServiceContext, key: string): void {
  if (!ctx.permissions.has(key)) throw new AppError('forbidden');
}
