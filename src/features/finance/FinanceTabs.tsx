'use client';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useDsLang } from '@/ds/lang';

const TABS = [
  { href: '/dashboard/finance', en: 'Revenue', ar: 'الإيرادات' },
  { href: '/dashboard/finance/expenses', en: 'Expenses', ar: 'المصروفات' },
  { href: '/dashboard/finance/profit', en: 'Profit', ar: 'الربح' },
  { href: '/dashboard/finance/payroll', en: 'Payroll', ar: 'المرتبات' },
  { href: '/dashboard/finance/close', en: 'Close and export', ar: 'القفل والتصدير' },
] as const;

export function FinanceTabs() {
  const lang = useDsLang();
  const path = usePathname();
  return (
    <nav aria-label="Finance" className="mb-4 flex flex-wrap gap-1">
      {TABS.map((t) => <Link key={t.href} href={t.href} aria-current={path === t.href ? 'page' : undefined} className={`rounded-ds-md px-3 py-2 text-sm ${path === t.href ? 'bg-surface-sunken text-ink-primary' : 'text-ink-secondary hover:bg-surface-sunken'}`}>{t[lang]}</Link>)}
    </nav>
  );
}
