'use client';
import { useEffect, useState } from 'react';
import { useLocale } from '@/ui/context/LocaleContext';
import { isMockMode } from '@/ui/lib/runtime';
import { loadFastTripsAction } from './actions';
import { FastTripsSection } from './FastTripsSection';
import type { FastTripRow } from './schema';

const REFRESH_MS = 30_000;

/** The marketplace "Fast trips" section: loads once, then re-reads every 30 s while the tab is visible so bus positions do not go stale. No cards, no section. */
export function MarketplaceFastTrips() {
  const { locale } = useLocale();
  const [rows, setRows] = useState<FastTripRow[]>([]);
  useEffect(() => {
    if (isMockMode()) return;
    let live = true;
    const load = () => { if (document.visibilityState === 'visible') loadFastTripsAction().then((r) => { if (live && r.ok) setRows(r.rows); }, () => {}); };
    load();
    const id = window.setInterval(load, REFRESH_MS);
    document.addEventListener('visibilitychange', load);
    return () => { live = false; window.clearInterval(id); document.removeEventListener('visibilitychange', load); };
  }, []);
  return <FastTripsSection rows={rows} locale={locale === 'ar' ? 'ar' : 'en'} showCompany />;
}
