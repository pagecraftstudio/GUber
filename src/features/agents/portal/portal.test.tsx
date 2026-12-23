import { describe, expect, it, vi } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { toAgentContext, type AgentServiceContext } from './context';
import { makeAgentPortalService } from './service';
import { BranchesView, TeamView } from '@/components/agent/AgentViews';
import { SalesView } from '@/components/agent/SalesViews';

vi.mock('./actions', () => ({ createSaleAction: vi.fn(), showTicketsAction: vi.fn(), cancelRequestAction: vi.fn(), recordCashAction: vi.fn(), requestRefundAction: vi.fn(), addUserAction: vi.fn(), saveBranchAction: vi.fn(), setUserAction: vi.fn(), setUserBranchesAction: vi.fn() }));
const ID = '00000000-0000-4000-8000-000000000001';
const ctx = (perms: string[]): AgentServiceContext => ({ db: {} as never, agentId: 'a1', agentName: 'A', role: 'sales_agent', permissions: new Set(perms) });
const repo = () => ({ sellableTrips: vi.fn(async () => []), createSale: vi.fn(async () => undefined), tickets: vi.fn(async () => []), sales: vi.fn(async () => []), refunds: vi.fn(async () => []), wallets: vi.fn(async () => []), settlements: vi.fn(async () => []), cancelRequest: vi.fn(async () => undefined), recordCash: vi.fn(async () => undefined), requestRefund: vi.fn(async () => undefined), branches: vi.fn(async () => []), agreements: vi.fn(async () => []), team: vi.fn(async () => []), saveBranch: vi.fn(async () => 'b'), addUser: vi.fn(async () => undefined), setUser: vi.fn(async () => undefined), setUserBranches: vi.fn(async () => undefined) });

describe('agent portal', () => {
  it('context comes from agent_me, first agent, no agent -> null', () => {
    expect(toAgentContext({} as never, [])).toBeNull();
    const c = toAgentContext({} as never, [{ agent_id: 'x', name: 'N', role: 'owner', permissions: ['agent.users.manage'] }]);
    expect(c).toMatchObject({ agentId: 'x', role: 'owner' });
    expect(c?.permissions.has('agent.users.manage')).toBe(true);
    expect(() => toAgentContext({} as never, 'junk')).toThrow();
  });
  it('writes need the permission before anything reaches the repository', async () => {
    const r = repo(), s = makeAgentPortalService(r);
    await expect(s.saveBranch(ctx([]), { name: 'x' })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.addUser(ctx(['agent.branches.manage']), { email: 'a@b.co', role: 'owner' })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.team(ctx([]))).rejects.toMatchObject({ code: 'forbidden' });
    expect(r.saveBranch).not.toHaveBeenCalled();
    expect(r.addUser).not.toHaveBeenCalled();
  });
  it('input is validated; an agent id in the input is refused (strict)', async () => {
    const r = repo(), s = makeAgentPortalService(r), c = ctx(['agent.users.manage', 'agent.branches.manage']);
    await expect(s.addUser(c, { email: 'nope', role: 'owner' })).rejects.toBeTruthy();
    await expect(s.addUser(c, { email: 'a@b.co', role: 'god' })).rejects.toBeTruthy();
    await expect(s.saveBranch(c, { name: 'x', agentId: ID })).rejects.toBeTruthy();
    await s.setUserBranches(c, { agentUserId: ID, branchIds: [ID] });
    expect(r.setUserBranches).toHaveBeenCalledOnce();
    await s.saveBranch(c, { name: ' Tama ', phone: '' });
    expect(r.saveBranch).toHaveBeenCalledWith(c, expect.objectContaining({ name: 'Tama', phone: undefined, status: 'active' }));
  });
  it('views: manage controls only for people who can manage', () => {
    const b = [{ id: ID, name: 'Tama', address: null, city: 'Tama', governorate: null, phone: null, status: 'active' as const }];
    expect(renderToStaticMarkup(<BranchesView branches={b} canManage={false} notice={null} />)).not.toContain('Add a branch');
    expect(renderToStaticMarkup(<BranchesView branches={b} canManage notice="saved" />)).toContain('Add a branch');
    const html = renderToStaticMarkup(<TeamView team={[{ id: ID, email: 's@x.co', fullName: 'S', role: 'sales_agent', status: 'active', branchIds: [ID] }]} branches={b} notice="rule" />);
    expect(html).toContain('Works in these branches');
    expect(html).toContain('at least one active owner');
  });
  it('money reads and sale actions need their own permission', async () => {
    const r = repo(), s = makeAgentPortalService(r);
    await expect(s.wallets(ctx([]))).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.settlements(ctx(['agent.wallet.read']))).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.recordCash(ctx(['agent.bookings.cancel']), { requestId: ID })).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.requestRefund(ctx(['agent.bookings.cancel']), { requestId: ID, agentId: ID })).rejects.toBeTruthy();
    await s.requestRefund(ctx(['agent.bookings.cancel']), { requestId: ID, reason: ' changed mind ' });
    expect(r.requestRefund).toHaveBeenCalledWith(expect.anything(), ID, 'changed mind');
  });
  it('sales view: refund and cash buttons follow state and permission', () => {
    const sale = (status: string, mode = 'cash') => ({ id: ID, reference: 'R1', status, mode, company: 'Co', route: 'A-B', departureAt: '2030-01-01T10:00:00Z', customer: 'Sara', seats: 1, total: 100, holdExpiresAt: null, reason: null });
    const html = (st: string, can: boolean) => renderToStaticMarkup(<SalesView sales={[sale(st)]} refunds={[]} canCancel={can} canCollect={can} notice={null} />);
    expect(html('confirmed', true)).toContain('Request refund');
    expect(html('confirmed', false)).not.toContain('Request refund');
    expect(html('approved_awaiting_payment', true)).toContain('Record cash');
    expect(html('rejected', true)).not.toContain('Cancel request');
  });
  it('a sale is validated and the agent id is never accepted from input', async () => {
    const r = repo(), s = makeAgentPortalService(r), c = ctx(['agent.bookings.create', 'agent.bookings.read']);
    const ok = { tripId: ID, branchId: ID, customerName: ' Sara ', customerPhone: '+201003456781', seats: '2', mode: 'cash', idempotencyKey: 'key-12345678' };
    await expect(makeAgentPortalService(r).createSale(ctx([]), ok)).rejects.toMatchObject({ code: 'forbidden' });
    await expect(s.createSale(c, { ...ok, agentId: ID })).rejects.toBeTruthy();
    await expect(s.createSale(c, { ...ok, mode: 'card' })).rejects.toBeTruthy();
    await expect(s.createSale(c, { ...ok, seats: '0' })).rejects.toBeTruthy();
    await s.createSale(c, ok);
    expect(r.createSale).toHaveBeenCalledWith(c, expect.objectContaining({ customerName: 'Sara', seats: 2 }));
    await expect(s.tickets(c, 'not-an-id')).rejects.toBeTruthy();
  });
});

describe('agent portal language', () => {
  it('parses the cookie: Arabic only when asked, English otherwise', async () => {
    const { parseAgentLang } = await import('./lang');
    expect([parseAgentLang('ar'), parseAgentLang('en'), parseAgentLang(undefined), parseAgentLang('fr')]).toEqual(['ar', 'en', 'en', 'en']);
  });
  it('renders Arabic copy and has the same keys in both languages', async () => {
    const { AGENT_TEXT } = await import('./text');
    const keys = (o: object): string[] => Object.entries(o).flatMap(([k, v]) => (v && typeof v === 'object' ? keys(v).map((s) => `${k}.${s}`) : [k]));
    expect(keys(AGENT_TEXT.ar)).toEqual(keys(AGENT_TEXT.en));
    const html = renderToStaticMarkup(<BranchesView branches={[]} canManage notice="saved" lang="ar" />);
    expect(html).toContain('الفروع');
    expect(html).not.toContain('Add a branch');
  });
});
