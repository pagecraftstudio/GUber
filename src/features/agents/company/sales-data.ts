import { z } from 'zod';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createClient } from '@/lib/supabase/server';

const num = z.coerce.number();
const requestRow = z.object({ id: z.string(), reference: z.string(), status: z.string(), hold_expires_at: z.string().nullable(), agent_name: z.string(), branch_name: z.string(), route_name: z.string(),
  departure_at: z.string(), customer_name: z.string(), seats: num, total_amount: num, collection_mode: z.string(), decision_reason: z.string().nullable() });
const refundRow = z.object({ id: z.string(), reference: z.string(), agent_name: z.string(), status: z.string(), requested_amount: num, policy_allowed_amount: num, policy_window_hours: num, reason: z.string().nullable(), decision_reason: z.string().nullable() });
const walletRow = z.object({ id: z.string(), agent_name: z.string(), available_balance: num, reserved_balance: num, status: z.string() });
const settlementRow = z.object({ id: z.string(), agent_name: z.string(), period_start: z.string(), period_end: z.string(), status: z.string(), gross_sales: num, commission_total: num, operator_net_due: num, payment_reference: z.string().nullable() });

export type SaleRow = { id: string; reference: string; status: string; agent: string; branch: string; route: string; departureAt: string; customer: string; seats: number; total: number; mode: string; holdExpiresAt: string | null; reason: string | null };
export type RefundRow = { id: string; reference: string; agent: string; status: string; amount: number; allowed: number; windowHours: number; reason: string | null; decision: string | null };
export type WalletRow = { id: string; agent: string; available: number; reserved: number; status: string };
export type SettlementRow = { id: string; agent: string; from: string; to: string; status: string; gross: number; commission: number; netDue: number; reference: string | null };

/** Every function derives the company from the session and checks agents.read itself; requireTenant is the page-level guard. */
async function rpc<T>(fn: string, schema: z.ZodType<T[]>): Promise<T[]> {
  await requireTenant(PERMISSIONS.agentsRead);
  const r = await (await createClient()).rpc(fn);
  if (r.error) throw new Error(`${fn}_unavailable`);
  return schema.parse(r.data);
}

export async function loadSales(): Promise<{ sales: SaleRow[]; refunds: RefundRow[] }> {
  const [a, b] = await Promise.all([rpc('company_agent_booking_requests', z.array(requestRow)), rpc('company_agent_refund_requests', z.array(refundRow))]);
  return {
    sales: a.map((x) => ({ id: x.id, reference: x.reference, status: x.status, agent: x.agent_name, branch: x.branch_name, route: x.route_name, departureAt: x.departure_at, customer: x.customer_name, seats: x.seats, total: x.total_amount, mode: x.collection_mode, holdExpiresAt: x.hold_expires_at, reason: x.decision_reason })),
    refunds: b.map((x) => ({ id: x.id, reference: x.reference, agent: x.agent_name, status: x.status, amount: x.requested_amount, allowed: x.policy_allowed_amount, windowHours: x.policy_window_hours, reason: x.reason, decision: x.decision_reason })),
  };
}
export async function loadMoney(): Promise<{ wallets: WalletRow[]; settlements: SettlementRow[] }> {
  const [w, s] = await Promise.all([rpc('company_agent_wallets', z.array(walletRow)), rpc('company_agent_settlements', z.array(settlementRow))]);
  return {
    wallets: w.map((x) => ({ id: x.id, agent: x.agent_name, available: x.available_balance, reserved: x.reserved_balance, status: x.status })),
    settlements: s.map((x) => ({ id: x.id, agent: x.agent_name, from: x.period_start, to: x.period_end, status: x.status, gross: x.gross_sales, commission: x.commission_total, netDue: x.operator_net_due, reference: x.payment_reference })),
  };
}
