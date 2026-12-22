import { z } from 'zod';
import type { PlatformServiceContext } from '@/lib/service/context';

const num = z.coerce.number();
const queueRow = z.array(z.object({ id: z.string(), company_name: z.string(), agent_name: z.string(), route_name: z.string(), departure_at: z.string(), seats: num, hold_expires_at: z.string(), created_at: z.string() }));
const approverRow = z.array(z.object({ user_id: z.string(), email: z.string(), role: z.string(), can_decide: z.boolean() }));

export type QueueItem = { id: string; company: string; agent: string; route: string; departureAt: string; seats: number; holdExpiresAt: string; createdAt: string };
export type Approver = { id: string; email: string; role: string; canDecide: boolean };
export type WalletAdminRow = { id: string; agent: string; company: string; available: number; reserved: number; status: string };
export type TopupPair = { value: string; label: string };

/** Queue: only approvers pass the function's own check; anyone else gets null (the section is simply not shown). */
export async function loadPlatformMoney(ctx: PlatformServiceContext, isSuper: boolean) {
  const [q, w, p, a] = await Promise.all([
    ctx.db.rpc('platform_agent_booking_queue'),
    ctx.db.from('agent_wallet_accounts').select('id,available_balance,reserved_balance,status,agents(name),companies(name)').order('created_at', { ascending: false }).limit(200),
    isSuper ? ctx.db.rpc('admin_platform_approvers') : Promise.resolve({ data: null, error: null }),
    isSuper ? ctx.db.from('agent_operator_agreements').select('agent_id,company_id,agents(name),companies(name)').eq('status', 'active') : Promise.resolve({ data: [], error: null }),
  ]);
  const queue = q.error ? null : queueRow.parse(q.data).map((x): QueueItem => ({ id: x.id, company: x.company_name, agent: x.agent_name, route: x.route_name, departureAt: x.departure_at, seats: x.seats, holdExpiresAt: x.hold_expires_at, createdAt: x.created_at }));
  type W = { id: string; available_balance: number | string; reserved_balance: number | string; status: string; agents: { name: string } | null; companies: { name: string } | null };
  const wallets = w.error ? [] : (w.data as unknown as W[]).map((x): WalletAdminRow => ({ id: x.id, agent: x.agents?.name ?? '-', company: x.companies?.name ?? '-', available: Number(x.available_balance), reserved: Number(x.reserved_balance), status: x.status }));
  const approvers = p.error || !p.data ? null : approverRow.parse(p.data).map((x): Approver => ({ id: x.user_id, email: x.email, role: x.role, canDecide: x.can_decide }));
  type A = { agent_id: string; company_id: string; agents: { name: string } | null; companies: { name: string } | null };
  const pairs = ((a.data ?? []) as unknown as A[]).map((x): TopupPair => ({ value: `${x.agent_id}:${x.company_id}`, label: `${x.agents?.name ?? '-'} · ${x.companies?.name ?? '-'}` }));
  return { queue, wallets, approvers, pairs };
}
