import { NextResponse } from 'next/server';
import { getAuthContext } from '@/lib/auth/context';
import { accessState, homePathFor } from '@/lib/auth/permissions';

export const dynamic = 'force-dynamic';

/**
 * Does the signed-in person have an operator area (company dashboard, driver app, platform admin)? Only used to decide whether the public headers show a
 * "My dashboard" button. The answer comes from the server-resolved identity; the destination still enforces its own guard.
 */
export async function GET() {
  const ctx = await getAuthContext();
  const state = accessState(ctx);
  const href = state === 'platform' || state === 'tenant' ? homePathFor(ctx) : null;
  return NextResponse.json({ href }, { headers: { 'Cache-Control': 'no-store' } });
}
