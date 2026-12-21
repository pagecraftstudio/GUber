import { describe, expect, it, vi } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { toAgentContext, type AgentServiceContext } from './context';
import { makeAgentPortalService } from './service';
import { BranchesView, TeamView } from '@/components/agent/AgentViews';

vi.mock('./actions', () => ({ addUserAction: vi.fn(), saveBranchAction: vi.fn(), setUserAction: vi.fn(), setUserBranchesAction: vi.fn() }));
const ID = '00000000-0000-4000-8000-000000000001';
const ctx = (perms: string[]): AgentServiceContext => ({ db: {} as never, agentId: 'a1', agentName: 'A', role: 'sales_agent', permissions: new Set(perms) });
const repo = () => ({ branches: vi.fn(async () => []), agreements: vi.fn(async () => []), team: vi.fn(async () => []), saveBranch: vi.fn(async () => 'b'), addUser: vi.fn(async () => undefined), setUser: vi.fn(async () => undefined), setUserBranches: vi.fn(async () => undefined) });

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
});
