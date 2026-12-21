import { describe, expect, it, vi } from 'vitest';
import { makeAgentService } from './service';
import { toAgentRows } from './schema';

import { platformCtx } from '@/test/helpers';
import type { PlatformRole } from '@/lib/auth/types';
const ctx = (role: PlatformRole) => platformCtx(role);
const repo = () => ({ list: vi.fn(async () => []), create: vi.fn(async () => ({ agentId: 'a' })), setStatus: vi.fn(async () => undefined) });

describe('agent service', () => {
  it('support can read but not write', async () => {
    const r = repo(), s = makeAgentService(r);
    await expect(s.list(ctx('support'))).resolves.toEqual([]);
    await expect(s.create(ctx('support'), { name: 'x', ownerEmail: 'a@b.co' })).rejects.toBeTruthy();
    await expect(s.setStatus(ctx('support'), '00000000-0000-4000-8000-000000000001', { status: 'active' })).rejects.toBeTruthy();
    expect(r.create).not.toHaveBeenCalled();
  });
  it('super admin: input is validated before the repository', async () => {
    const r = repo(), s = makeAgentService(r);
    await expect(s.create(ctx('super_admin'), { name: '', ownerEmail: 'nope' })).rejects.toBeTruthy();
    await expect(s.setStatus(ctx('super_admin'), 'not-a-uuid', { status: 'active' })).rejects.toBeTruthy();
    await expect(s.setStatus(ctx('super_admin'), '00000000-0000-4000-8000-000000000001', { status: 'pending' })).rejects.toBeTruthy();
    await s.create(ctx('super_admin'), { name: ' Tama ', ownerEmail: 'OWNER@X.CO', phone: '' });
    expect(r.create).toHaveBeenCalledWith(expect.anything(), expect.objectContaining({ name: 'Tama', ownerEmail: 'owner@x.co', phone: undefined }));
  });
  it('rows: owner and staff count come from active members only', () => {
    const [a] = toAgentRows([{ id: '1', name: 'A', status: 'active', phone: null, created_at: 'x', agent_users: [
      { role: 'owner', status: 'active', profiles: { email: 'o@x.co' } }, { role: 'sales_agent', status: 'disabled', profiles: { email: 's@x.co' } }] }]);
    expect(a).toMatchObject({ ownerEmail: 'o@x.co', staffCount: 1 });
  });
});
