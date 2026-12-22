import { mapDbError } from '@/lib/db/map-error';
import { AppError } from '@/lib/errors';
import type { AgentServiceContext } from './context';
import { agreementRawSchema, branchRawSchema, sellableRawSchema, ticketRawSchema, type SaleTicket, type SellableTrip, refundRawSchema, saleRawSchema, settlementRawSchema, teamRawSchema, walletRawSchema, type AgentAgreement, type Branch, type RefundRequest, type SaleRequest, type Settlement, type TeamMember, type Wallet } from './schema';
import type { z } from 'zod';
import type { createSaleSchema, addUserSchema, saveBranchSchema, setUserBranchesSchema, setUserSchema } from './schema';

/** Reads are RLS selects scoped to the caller's agent; every write is a SECURITY DEFINER RPC (0128) that takes the agent from the context, never from input. */
export type AgentPortalRepository = {
  branches(ctx: AgentServiceContext): Promise<Branch[]>;
  team(ctx: AgentServiceContext): Promise<TeamMember[]>;
  agreements(ctx: AgentServiceContext): Promise<AgentAgreement[]>;
  sellableTrips(ctx: AgentServiceContext): Promise<SellableTrip[]>;
  createSale(ctx: AgentServiceContext, i: z.output<typeof createSaleSchema>): Promise<void>;
  tickets(ctx: AgentServiceContext, requestId: string): Promise<SaleTicket[]>;
  sales(ctx: AgentServiceContext): Promise<SaleRequest[]>;
  refunds(ctx: AgentServiceContext): Promise<RefundRequest[]>;
  wallets(ctx: AgentServiceContext): Promise<Wallet[]>;
  settlements(ctx: AgentServiceContext): Promise<Settlement[]>;
  cancelRequest(ctx: AgentServiceContext, requestId: string, reason?: string): Promise<void>;
  recordCash(ctx: AgentServiceContext, requestId: string, reference?: string): Promise<void>;
  requestRefund(ctx: AgentServiceContext, requestId: string, reason?: string): Promise<void>;
  saveBranch(ctx: AgentServiceContext, i: z.output<typeof saveBranchSchema>): Promise<string>;
  addUser(ctx: AgentServiceContext, i: z.output<typeof addUserSchema>): Promise<void>;
  setUser(ctx: AgentServiceContext, i: z.output<typeof setUserSchema>): Promise<void>;
  setUserBranches(ctx: AgentServiceContext, i: z.output<typeof setUserBranchesSchema>): Promise<void>;
};
const fail = (e: { message: string; code?: string } | null) => { if (e) throw mapDbError(e as never); };

/** One agent-scoped read RPC, validated. The agent id is the context's, never input. */
async function read<T>(ctx: AgentServiceContext, fn: string, schema: z.ZodType<T>): Promise<T> {
  const r = await ctx.db.rpc(fn, { p_agent: ctx.agentId });
  fail(r.error);
  const p = schema.safeParse(r.data);
  if (!p.success) throw new AppError('internal', { cause: p.error });
  return p.data;
}

export const agentPortalRepository: AgentPortalRepository = {
  async sellableTrips(ctx) {
    return (await read(ctx, 'agent_sellable_trips', sellableRawSchema)).map((x) => ({ id: x.trip_id, company: x.company_name, route: x.route_name, from: x.origin_name, to: x.destination_name, departureAt: x.departure_at, price: x.price, freeSeats: x.free_seats }));
  },
  async createSale(ctx, i) {
    fail((await ctx.db.rpc('agent_create_booking_request', { p_agent: ctx.agentId, p_branch: i.branchId, p_trip: i.tripId, p_customer_name: i.customerName, p_customer_phone: i.customerPhone, p_seats: i.seats, p_collection_mode: i.mode, p_idempotency_key: i.idempotencyKey })).error);
  },
  async tickets(ctx, requestId) {
    const r = await ctx.db.rpc('agent_request_tickets', { p_request: requestId });
    fail(r.error);
    const p = ticketRawSchema.safeParse(r.data);
    if (!p.success) throw new AppError('internal', { cause: p.error });
    return p.data.map((x) => ({ index: x.ticket_index, status: x.status, payload: x.qr_payload }));
  },
  async sales(ctx) {
    return (await read(ctx, 'agent_my_booking_requests', saleRawSchema)).map((x) => ({ id: x.id, reference: x.reference, status: x.status, mode: x.collection_mode, company: x.company_name, route: x.route_name, departureAt: x.departure_at, customer: x.customer_name, seats: x.seats, total: x.total_amount, holdExpiresAt: x.hold_expires_at, reason: x.decision_reason }));
  },
  async refunds(ctx) {
    return (await read(ctx, 'agent_my_refund_requests', refundRawSchema)).map((x) => ({ id: x.id, requestId: x.request_id, reference: x.reference, status: x.status, amount: x.requested_amount, policyAllowed: x.policy_allowed_amount, windowHours: x.policy_window_hours, decisionReason: x.decision_reason }));
  },
  async wallets(ctx) { return (await read(ctx, 'agent_my_wallets', walletRawSchema)).map((x) => ({ id: x.id, company: x.company_name, available: x.available_balance, reserved: x.reserved_balance, status: x.status })); },
  async settlements(ctx) {
    return (await read(ctx, 'agent_my_settlements', settlementRawSchema)).map((x) => ({ id: x.id, company: x.company_name, from: x.period_start, to: x.period_end, status: x.status, gross: x.gross_sales, commission: x.commission_total, netDue: x.operator_net_due, reference: x.payment_reference }));
  },
  async cancelRequest(ctx, requestId, reason) { fail((await ctx.db.rpc('agent_cancel_booking_request', { p_request: requestId, p_reason: reason ?? null })).error); },
  async recordCash(ctx, requestId, reference) { fail((await ctx.db.rpc('agent_record_cash_collection', { p_request: requestId, p_reference: reference ?? null })).error); },
  async requestRefund(ctx, requestId, reason) { fail((await ctx.db.rpc('agent_create_refund_request', { p_request: requestId, p_reason: reason ?? null })).error); },
  async branches(ctx) {
    const r = await ctx.db.from('agent_branches').select('id, name, address, city, governorate, phone, status').eq('agent_id', ctx.agentId).order('name');
    fail(r.error);
    const p = branchRawSchema.safeParse(r.data);
    if (!p.success) throw new AppError('internal', { cause: p.error });
    return p.data;
  },
  async agreements(ctx) {
    const r = await ctx.db.rpc('agent_my_agreements', { p_agent: ctx.agentId });
    fail(r.error);
    const p = agreementRawSchema.safeParse(r.data);
    if (!p.success) throw new AppError('internal', { cause: p.error });
    return p.data.map((a) => ({ id: a.id, companyName: a.company_name, status: a.status, rate: a.commission_rate, modes: a.payment_modes, cycle: a.settlement_cycle, routeCount: a.route_count }));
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
