import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { NextRequest } from 'next/server';
import { setLogSink } from '@/lib/log';
import { POST } from './route';

const SECRET = 's'.repeat(32);
const ok = { to: ['a@example.test'], subject: 'Job failed', text: 'details' };
const call = (body: unknown, auth?: string) => POST(new NextRequest('https://app.example.test/api/internal/send-email', {
  method: 'POST', body: JSON.stringify(body), headers: { 'content-type': 'application/json', ...(auth ? { authorization: auth } : {}) },
}));
let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
  setLogSink(() => {});
  vi.stubEnv('RESEND_API_KEY', 're_test'); vi.stubEnv('EMAIL_INTERNAL_SECRET', SECRET); vi.stubEnv('EMAIL_FROM', 'alerts@example.test');
  fetchMock = vi.fn(async () => new Response(JSON.stringify({ id: 'msg_1' }), { status: 200 }));
  vi.stubGlobal('fetch', fetchMock);
});
afterEach(() => { vi.unstubAllEnvs(); vi.unstubAllGlobals(); });

describe('POST /api/internal/send-email', () => {
  it('rejects a missing or wrong secret and sends nothing', async () => {
    expect((await call(ok)).status).toBe(401);
    expect((await call(ok, 'Bearer wrong')).status).toBe(401);
    expect(fetchMock).not.toHaveBeenCalled();
  });
  it('is 503 when not configured, even with a matching header', async () => {
    vi.stubEnv('RESEND_API_KEY', '');
    expect((await call(ok, `Bearer ${SECRET}`)).status).toBe(503);
  });
  it('validates the body (recipient cap, bad address)', async () => {
    expect((await call({ ...ok, to: ['nope'] }, `Bearer ${SECRET}`)).status).toBe(400);
    expect((await call({ ...ok, to: Array(6).fill('a@example.test') }, `Bearer ${SECRET}`)).status).toBe(400);
  });
  it('sends through Resend with the configured from', async () => {
    const res = await call(ok, `Bearer ${SECRET}`);
    expect(await res.json()).toEqual({ id: 'msg_1' });
    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe('https://api.resend.com/emails');
    expect(JSON.parse(init.body)).toMatchObject({ from: 'alerts@example.test', to: ok.to });
  });
  it('maps a provider failure to 502 without leaking detail', async () => {
    fetchMock.mockResolvedValueOnce(new Response('{"message":"bad key re_test"}', { status: 403 }));
    const res = await call(ok, `Bearer ${SECRET}`);
    expect(res.status).toBe(502);
    expect(JSON.stringify(await res.json())).not.toMatch(/re_test/);
  });
});
