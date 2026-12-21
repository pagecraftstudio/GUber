import { ROLE_SETS } from '@/features/platform/permissions';
import type { PlatformRole } from '@/lib/auth/types';

export type AdminNavItem = {
  href: string;
  label: string;
  /** false = page not built yet (later subphase). Rendered disabled, never as a dead link. */
  available: boolean;
  /** Roles that see the item. Visibility only; every page and RPC still authorizes on its own. */
  roles: readonly PlatformRole[];
};

const ALL = ROLE_SETS.anyStaff;

// 7.6 decision: every platform role may browse every section (read-only for most); mutations are gated per action by ROLE_SETS.
export const ADMIN_NAV: readonly AdminNavItem[] = [
  { href: '/admin', label: 'Overview', available: true, roles: ALL },
  { href: '/admin/companies', label: 'Companies', available: true, roles: ALL },
  { href: '/admin/subscriptions', label: 'Subscriptions', available: true, roles: ALL },
  { href: '/admin/plans', label: 'Plans', available: true, roles: ALL },
  { href: '/admin/agents', label: 'Sales agents', available: true, roles: ALL },
  { href: '/admin/audit-logs', label: 'Audit logs', available: true, roles: ALL },
  // Rating moderation is super_admin only (hiding and listing are both refused by the database for any other role): hidden from everyone else.
  // Security review (P9c): who opened which company, who signed in from a new device. Super admin only, like the actions inside it.
  { href: '/admin/security-review', label: 'Security review', available: true, roles: ROLE_SETS.superAdminOnly },
  // Platform analytics (P10c): aggregates only. Super admin only.
  { href: '/admin/analytics', label: 'Analytics', available: true, roles: ROLE_SETS.superAdminOnly },
  { href: '/admin/ratings', label: 'Ratings', available: true, roles: ROLE_SETS.superAdminOnly },
];

export const navFor = (role: PlatformRole | null): AdminNavItem[] =>
  role ? ADMIN_NAV.filter((i) => i.roles.includes(role)) : [];

/** Exact match for the overview, prefix match for sections. */
export const isNavActive = (href: string, pathname: string): boolean =>
  href === '/admin' ? pathname === '/admin' : pathname === href || pathname.startsWith(`${href}/`);
