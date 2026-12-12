import { beforeEach, describe, expect, it, vi } from 'vitest';
import { NextRequest } from 'next/server';

vi.mock('server-only', () => ({}));
vi.mock('@/lib/env', () => ({ getEnv: () => ({ NEXT_PUBLIC_SUPABASE_URL: 'https://x.supabase.test', NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'k'.repeat(30), NEXT_PUBLIC_SITE_URL: 'https://app.example.test' }) }));
const rpc = vi.fn();
vi.mock('@supabase/supabase-js', () => ({ createClient: () => ({ rpc }) }));
const { GET } = await import('@/app/api/public/places/route');
const { resetAnonClientForTests } = await import('./handler');
const get = (qs: string) => GET(new NextRequest(`https://app.example.test/api/public/places${qs}`));
const row = { slug: 'fayoum', kind: 'city', name_ar: 'الفيوم', name_en: 'Fayoum', governorate_ar: 'الفيوم', governorate_en: 'Fayoum', match: 'text', distance_km: null };
beforeEach(() => { rpc.mockReset(); resetAnonClientForTests(); });

describe('GET /api/public/places', () => {
  it('passes a valid query to the RPC and returns the rows', async () => {
    rpc.mockResolvedValue({ data: [row], error: null });
    const res = await get('?q=fay');
    expect(res.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith('public_place_suggest', { p_q: 'fay', p_limit: 8 });
    expect((await res.json()).data[0].slug).toBe('fayoum');
  });
  it.each(['', '?q=', '?q=%20', '?q=a&q=b', '?q=a&x=1', `?q=${'a'.repeat(61)}`, '?q=%3Cscript%3E'])('rejects %s without calling the database', async (qs) => {
    expect((await get(qs)).status).toBe(400);
    expect(rpc).not.toHaveBeenCalled();
  });
  it('a database failure is a generic 502, never the upstream message', async () => {
    rpc.mockResolvedValue({ data: null, error: { code: 'XX000', message: 'secret detail' }, status: 500 });
    const res = await get('?q=fay');
    expect(res.status).toBe(502);
    expect(JSON.stringify(await res.json())).not.toContain('secret');
  });
  it('drops columns outside the allow-list shape (bad shape is a 502)', async () => {
    rpc.mockResolvedValue({ data: [{ ...row, match: 'other' }], error: null });
    expect((await get('?q=fay')).status).toBe(502);
  });
});
