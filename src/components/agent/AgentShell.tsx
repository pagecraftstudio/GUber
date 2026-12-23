import Link from 'next/link';
import type { ReactNode } from 'react';
import { Logo } from '@/ds/brand/Logo';
import { SubmitButton } from '@/ds/primitives/Button';
import type { Lang } from '@/ds/format';
import { DsLangProvider } from '@/ds/lang';
import { AGENT_TEXT } from '@/features/agents/portal/text';
import { AgentLangToggle } from './AgentLangToggle';

const NAV = [
  { href: '/agent', key: 'overview', need: null },
  { href: '/agent/agreements', key: 'agreements', need: null },
  { href: '/agent/sell', key: 'sell', need: 'agent.bookings.create' },
  { href: '/agent/sales', key: 'sales', need: 'agent.bookings.read' },
  { href: '/agent/money', key: 'money', need: 'agent.wallet.read' },
  { href: '/agent/reports', key: 'reports', need: 'agent.reports.read' },
  { href: '/agent/branches', key: 'branches', need: null },
  { href: '/agent/team', key: 'team', need: 'agent.users.manage' },
] as const;

/** Sales-agent portal frame. Server component. A link is shown only if the person may use the page; the page and Postgres still check. */
export function AgentShell({ agentName, role, permissions, logoutAction, lang = 'en', children }: { agentName: string; role: string; permissions: ReadonlySet<string>; logoutAction: () => void; lang?: Lang; children: ReactNode }) {
  const t = AGENT_TEXT[lang].nav;
  return (
    <DsLangProvider value={lang}>
    <div lang={lang} dir={lang === 'ar' ? 'rtl' : 'ltr'} className="min-h-screen bg-surface-page text-ink-primary">
      <header className="border-b border-line-default bg-surface-card">
        <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-3 px-4 py-3">
          <div className="min-w-0">
            <Logo size="sm" tone="auto" />
            <p className="mt-1 truncate text-[13px] text-ink-secondary"><bdi>{agentName}</bdi> · {AGENT_TEXT[lang].roles[role] ?? role.replace('_', ' ')}</p>
          </div>
          <nav aria-label={t.label} className="flex flex-wrap items-center gap-1">
            {NAV.filter((n) => !n.need || permissions.has(n.need)).map((n) => (
              <Link key={n.href} href={n.href} className="rounded-ds-md px-3 py-2 text-sm text-ink-secondary hover:bg-surface-sunken">{t[n.key]}</Link>
            ))}
            <AgentLangToggle lang={lang} />
            <form action={logoutAction}><SubmitButton variant="secondary">{t.signOut}</SubmitButton></form>
          </nav>
        </div>
      </header>
      <main id="main-content" tabIndex={-1} className="mx-auto max-w-5xl px-4 py-6 outline-none">{children}</main>
    </div>
    </DsLangProvider>
  );
}
