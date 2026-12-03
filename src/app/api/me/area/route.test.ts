import { beforeEach, describe, expect, it, vi } from 'vitest';

const holder = vi.hoisted(() => ({ state: 'anonymous' }));
vi.mock('@/lib/auth/context', () => ({ getAuthContext: async () => ({}) }));
vi.mock('@/lib/auth/permissions', () => ({ accessState: () => holder.state, homePathFor: () => '/dashboard' }));
import { GET } from './route';

describe('GET /api/me/area', () => {
  beforeEach(() => { holder.state = 'anonymous'; });
  it.each([['anonymous', null], ['customer', null], ['deactivated', null], ['tenant_locked', null], ['tenant', '/dashboard'], ['platform', '/dashboard']])('%s -> %s', async (s, href) => {
    holder.state = s;
    const res = await GET();
    expect(await res.json()).toEqual({ href });
    expect(res.headers.get('cache-control')).toBe('no-store');
  });
});
