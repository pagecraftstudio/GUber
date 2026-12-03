import { beforeEach, describe, expect, it, vi } from 'vitest';
import { NextRequest } from 'next/server';

const holder = vi.hoisted(() => ({ ctx: null as null | { state: string } }));
vi.mock('@/lib/auth/context', () => ({ getAuthContext: async () => holder.ctx }));
vi.mock('@/lib/auth/permissions', () => ({
  homePathFor: (c: { state: string }) => (c.state === 'tenant' ? '/dashboard' : '/my-bookings'),
  landingPathFor: (c: { state: string }) => (c.state === 'customer' ? '/my-bookings' : '/'),
}));
import { GET } from './route';

const go = async (qs = '') => new URL((await GET(new NextRequest(`https://app.example.test/continue${qs}`))).headers.get('location')!).pathname;

describe('GET /continue', () => {
  beforeEach(() => { holder.ctx = { state: 'tenant' }; });
  it('signed out -> login', async () => { holder.ctx = null; expect(await go()).toBe('/login'); });
  it('staff after a sign-in -> the public side, not the dashboard', async () => { expect(await go()).toBe('/'); });
  it('staff with an allow-listed next -> that page', async () => { expect(await go('?next=%2Fmy-bookings')).toBe('/my-bookings'); });
  it('an unsafe next is ignored', async () => { expect(await go('?next=https%3A%2F%2Fevil.test')).toBe('/'); });
  it('the "My dashboard" click (area=1) -> the staff area', async () => { expect(await go('?area=1')).toBe('/dashboard'); });
  it('a customer after a sign-in -> their portal', async () => { holder.ctx = { state: 'customer' }; expect(await go()).toBe('/my-bookings'); });
});
