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

export const requestIdSchema = z.strictObject({ requestId: idSchema, reason: z.string().trim().max(500).optional().transform((v) => (v ? v : undefined)), reference: z.string().trim().max(120).optional().transform((v) => (v ? v : undefined)) });

export type SaleRequest = { id: string; reference: string; status: string; mode: string; company: string; route: string; departureAt: string; customer: string; seats: number; total: number; holdExpiresAt: string | null; reason: string | null };
export const saleRawSchema = z.array(z.object({
  id: z.string(), reference: z.string(), status: z.string(), collection_mode: z.string(), company_name: z.string(), route_name: z.string(), departure_at: z.string(), customer_name: z.string(),
  seats: z.coerce.number(), total_amount: z.coerce.number(), hold_expires_at: z.string().nullable(), decision_reason: z.string().nullable(),
}));
export type Wallet = { id: string; company: string; available: number; reserved: number; status: string };
export const walletRawSchema = z.array(z.object({ id: z.string(), company_name: z.string(), available_balance: z.coerce.number(), reserved_balance: z.coerce.number(), status: z.string() }));
export type Settlement = { id: string; company: string; from: string; to: string; status: string; gross: number; commission: number; netDue: number; reference: string | null };
export const settlementRawSchema = z.array(z.object({
  id: z.string(), company_name: z.string(), period_start: z.string(), period_end: z.string(), status: z.string(), gross_sales: z.coerce.number(), commission_total: z.coerce.number(),
  operator_net_due: z.coerce.number(), payment_reference: z.string().nullable(),
}));
export type RefundRequest = { id: string; requestId: string; reference: string; status: string; amount: number; policyAllowed: number; windowHours: number; decisionReason: string | null };
export const refundRawSchema = z.array(z.object({
  id: z.string(), request_id: z.string(), reference: z.string(), status: z.string(), requested_amount: z.coerce.number(), policy_allowed_amount: z.coerce.number(), policy_window_hours: z.number(), decision_reason: z.string().nullable(),
}));

export const createSaleSchema = z.strictObject({
  tripId: idSchema, branchId: idSchema, customerName: z.string().trim().min(1).max(120), customerPhone: z.string().trim().min(6).max(30),
  seats: z.coerce.number().int().min(1).max(20), mode: z.enum(['cash', 'prepaid']), idempotencyKey: z.string().trim().min(8).max(100),
});
export type SellableTrip = { id: string; company: string; route: string; from: string; to: string; departureAt: string; price: number; freeSeats: number };
export const sellableRawSchema = z.array(z.object({
  trip_id: z.string(), company_name: z.string(), route_name: z.string(), origin_name: z.string(), destination_name: z.string(), departure_at: z.string(), price: z.coerce.number(), free_seats: z.number(),
}));
export const ticketRawSchema = z.array(z.object({ ticket_index: z.number(), status: z.string(), qr_payload: z.string().nullable() }));
export type SaleTicket = { index: number; status: string; payload: string | null };
