'use client';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useDsLang } from '@/ds/lang';

const TABS = [
  { href: '/dashboard/agents', en: 'Agreements', ar: 'الاتفاقات' },
  { href: '/dashboard/agents/sales', en: 'Sales', ar: 'المبيعات' },
  { href: '/dashboard/agents/money', en: 'Money', ar: 'الفلوس' },
  { href: '/dashboard/agents/reports', en: 'Reports', ar: 'التقارير' },
] as const;

export function AgentsTabs() {
  const lang = useDsLang();
  const path = usePathname();
  return (
    <nav aria-label="Sales agents" className="mb-4 flex flex-wrap gap-1">
      {TABS.map((t) => <Link key={t.href} href={t.href} aria-current={path === t.href ? 'page' : undefined} className={`rounded-ds-md px-3 py-2 text-sm ${path === t.href ? 'bg-surface-sunken text-ink-primary' : 'text-ink-secondary hover:bg-surface-sunken'}`}>{t[lang]}</Link>)}
    </nav>
  );
}
