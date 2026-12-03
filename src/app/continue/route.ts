import { NextResponse, type NextRequest } from 'next/server';
import { getAuthContext } from '@/lib/auth/context';
import { homePathFor, landingPathFor } from '@/lib/auth/permissions';
import { CUSTOMER_LOGIN_PATH } from '@/lib/auth/paths';
import { safeNextPath } from '@/lib/auth/redirect';

/**
 * Post-login dispatcher. After a sign-in everyone lands on the public side (a customer on /my-bookings) unless `next` names a page: staff are NOT sent to
 * their dashboard automatically. `?area=1` (the "My dashboard" button) is the click that goes to the area the SERVER-RESOLVED identity belongs to:
 * platform admin -> /admin, staff -> /dashboard, driver -> /driver.
 * Role comes from my_context() (auth.uid() -> memberships), never from the URL or user_metadata.
 * `next` is honoured only through the open-redirect allow-list, and the destination's own guard still decides.
 */
export async function GET(request: NextRequest) {
  const ctx = await getAuthContext();
  if (!ctx) return NextResponse.redirect(new URL(CUSTOMER_LOGIN_PATH, request.nextUrl));
  const area = request.nextUrl.searchParams.get('area') === '1';
  const target = area ? homePathFor(ctx) : safeNextPath(request.nextUrl.searchParams.get('next'), landingPathFor(ctx));
  return NextResponse.redirect(new URL(target, request.nextUrl));
}
