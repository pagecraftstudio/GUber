import 'server-only';
import { notFound, redirect } from 'next/navigation';
import { getAuthContext } from './context';
import { COMPANY_LOGIN_PATH, CUSTOMER_LOGIN_PATH, CUSTOMER_HOME_PATH } from './paths';
import { safeNextPath } from './redirect';
import { accessState, activeMembership, can, hasPlatformRole, homePathFor, isActing } from './permissions';
import type { AuthContext, Membership, PlatformRole } from './types';

export type TenantContext = AuthContext & { membership: Membership };

/**
 * Server-side guards. Call them from layouts/pages/actions. proxy.ts only does a coarse "is there a session"
 * redirect for UX; these are the actual gates (they re-verify with the database on every request).
 */

export async function requireUser(): Promise<AuthContext> {
  const ctx = await getAuthContext();
  if (!ctx) redirect(COMPANY_LOGIN_PATH); // staff-area helper; customers use requireCustomer()
  return ctx;
}

/**
 * Any signed-in, active account may use the customer side: browse, book, subscribe. Company staff, drivers and platform admins are people too,
 * and they are NOT bounced to their operator area (they open it with the "My dashboard" button). Being a customer is not a role: it is owning
 * customers rows (user_id = auth.uid()), and data access is enforced by RLS on those rows, never by this guard. A deactivated account is the only exception.
 */
export async function requireCustomer(next: string = CUSTOMER_HOME_PATH): Promise<AuthContext> {
  const ctx = await getAuthContext();
  // `next` is where the sign-in brings them back to; it is re-checked against the allow-list on the login page and /continue.
  if (!ctx) redirect(`${CUSTOMER_LOGIN_PATH}?next=${encodeURIComponent(safeNextPath(next, CUSTOMER_HOME_PATH))}`);
  if (accessState(ctx) === 'deactivated') redirect(homePathFor(ctx));
  return ctx;
}

/** Signed-in tenant staff with a usable (non-suspended) company. Optionally also requires a permission. */
export async function requireTenant(permission?: string): Promise<TenantContext> {
  const ctx = await requireUser();
  if (!isActing(ctx) && accessState(ctx) !== 'tenant') redirect(homePathFor(ctx));
  const membership = activeMembership(ctx);
  if (!membership) redirect(homePathFor(ctx));
  if (permission && !can(ctx, permission)) redirect('/dashboard?error=forbidden');
  return { ...ctx, membership };
}

/** Active driver of a usable company (permission-driven, not role-name driven). Boarding itself is re-authorized per call in Postgres. */
export async function requireDriver(): Promise<TenantContext> {
  const ctx = await requireTenant();
  if (!can(ctx, 'trips.read_assigned')) redirect(homePathFor(ctx));
  return ctx;
}

/** Platform staff only. Unknown to everyone else (404, not 403) so /admin is not discoverable. */
export async function requirePlatform(allowed?: readonly PlatformRole[]): Promise<AuthContext> {
  const ctx = await getAuthContext();
  if (!ctx) redirect(`${COMPANY_LOGIN_PATH}?next=/admin`);
  if (!hasPlatformRole(ctx, allowed)) notFound();
  return ctx;
}
