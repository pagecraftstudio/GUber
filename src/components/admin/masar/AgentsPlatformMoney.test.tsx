import { describe, expect, it, vi } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { AgentsPlatformMoney } from './AgentsPlatformMoney';

vi.mock('@/features/agents/platform-money', () => ({ platformDecideAction: vi.fn(), walletTopupAction: vi.fn(), setApproverAction: vi.fn() }));
const q = { id: 'a', company: 'Co', agent: 'Ag', route: 'A-B', departureAt: '2030-01-01T10:00:00Z', seats: 2, holdExpiresAt: '2030-01-01T09:00:00Z', createdAt: '2030-01-01T08:00:00Z' };
const base = { queue: [q], wallets: [], approvers: null, pairs: [{ value: 'x:y', label: 'Ag · Co' }], topupKey: 'key-12345678' };

describe('platform agent money', () => {
  it('queue only for approvers, top-up only for super admin, approver list only when loaded', () => {
    const full = renderToStaticMarkup(<AgentsPlatformMoney {...base} approvers={[{ id: 'u', email: 'a@b.c', role: 'support', canDecide: false }]} isSuper />);
    expect(full).toContain('Approve');
    expect(full).toContain('Record top-up');
    expect(full).toContain('Allow');
    const support = renderToStaticMarkup(<AgentsPlatformMoney {...base} queue={null} isSuper={false} />);
    expect(support).not.toContain('Approve');
    expect(support).not.toContain('Record top-up');
    expect(support).not.toContain('Allow');
  });
});
