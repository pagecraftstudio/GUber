import Link from 'next/link';
import type { ReactNode } from 'react';
import { Logo } from '@/ds/brand/Logo';
import { SubmitButton } from '@/ds/primitives/Button';

const NAV = [
  { href: '/agent', label: 'Overview', need: null },
  { href: '/agent/agreements', label: 'Agreements', need: null },
  { href: '/agent/sell', label: 'Sell', need: 'agent.bookings.create' },
  { href: '/agent/sales', label: 'Sales', need: 'agent.bookings.read' },
  { href: '/agent/money', label: 'Money', need: 'agent.wallet.read' },
  { href: '/agent/reports', label: 'Reports', need: 'agent.reports.read' },
  { href: '/agent/branches', label: 'Branches', need: null },
  { href: '/agent/team', label: 'Team', need: 'agent.users.manage' },
] as const;

/** Sales-agent portal frame. Server component. A link is shown only if the person may use the page; the page and Postgres still check. */
export function AgentShell({ agentName, role, permissions, logoutAction, children }: { agentName: string; role: string; permissions: ReadonlySet<string>; logoutAction: () => void; children: ReactNode }) {
  return (
    <div className="min-h-screen bg-surface-page text-ink-primary">
      <header className="border-b border-line-default bg-surface-card">
        <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-3 px-4 py-3">
          <div className="min-w-0">
            <Logo size="sm" tone="auto" />
            <p className="mt-1 truncate text-[13px] text-ink-secondary"><bdi>{agentName}</bdi> · {role.replace('_', ' ')}</p>
          </div>
          <nav aria-label="Agent" className="flex flex-wrap items-center gap-1">
            {NAV.filter((n) => !n.need || permissions.has(n.need)).map((n) => (
              <Link key={n.href} href={n.href} className="rounded-ds-md px-3 py-2 text-sm text-ink-secondary hover:bg-surface-sunken">{n.label}</Link>
            ))}
            <form action={logoutAction}><SubmitButton variant="secondary">Sign out</SubmitButton></form>
          </nav>
        </div>
      </header>
      <main id="main-content" tabIndex={-1} className="mx-auto max-w-5xl px-4 py-6 outline-none">{children}</main>
    </div>
  );
}
