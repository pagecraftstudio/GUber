'use client';
import { LayoutDashboard } from 'lucide-react';
import { useEffect, useState } from 'react';
import { MenuAction } from './AccountMenu';

/** "My dashboard" for people who have an operator area (company staff, drivers, platform admins); renders nothing for everyone else. Navigation is a click, never automatic. */
export function DashboardMenuAction({ label }: { label: string }) {
  const [href, setHref] = useState<string | null>(null);
  useEffect(() => {
    let live = true;
    fetch('/api/me/area', { cache: 'no-store' }).then((r) => (r.ok ? r.json() : null)).then((j) => { if (live && j && typeof j.href === 'string') setHref(j.href); }).catch(() => undefined);
    return () => { live = false; };
  }, []);
  return href ? <MenuAction icon={<LayoutDashboard size={16} strokeWidth={1.5} />} onClick={() => window.location.assign('/continue?area=1')}>{label}</MenuAction> : null;
}
