import { timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { z } from 'zod';
import { logger } from '@/lib/log';

/**
 * Sends one plain-text email through Resend. Called by the database job runner (pg_net), never by browsers.
 * Gate: `Authorization: Bearer <EMAIL_INTERNAL_SECRET>` (constant-time compare). Caps (5 recipients, 5000 chars) bound the damage
 * if the secret ever leaks. SERVER ONLY env: RESEND_API_KEY, EMAIL_INTERNAL_SECRET, EMAIL_FROM (an address on the verified domain).
 */
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const body = z.object({
  to: z.array(z.string().email().max(254)).min(1).max(5),
  subject: z.string().min(1).max(200),
  text: z.string().min(1).max(5000),
});

const sameSecret = (given: string, expected: string) => {
  const a = Buffer.from(given), b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
};

export async function POST(req: NextRequest) {
  const { RESEND_API_KEY: key, EMAIL_INTERNAL_SECRET: secret, EMAIL_FROM: from } = process.env;
  if (!key || !from || !secret || secret.length < 32) {
    logger.error('email.not_configured', {});
    return NextResponse.json({ error: 'not_configured' }, { status: 503 });
  }
  const token = (req.headers.get('authorization') ?? '').replace(/^Bearer /, '');
  if (!sameSecret(token, secret)) return new NextResponse(null, { status: 401 });

  const parsed = body.safeParse(await req.json().catch(() => null));
  if (!parsed.success) return NextResponse.json({ error: 'invalid_body' }, { status: 400 });

  const res = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ from, ...parsed.data }),
  });
  const out = (await res.json().catch(() => ({}))) as { id?: string };
  if (!res.ok) {
    logger.error('email.send_failed', { status: res.status });
    return NextResponse.json({ error: 'send_failed' }, { status: 502 });
  }
  return NextResponse.json({ id: out.id ?? null });
}
