'use client';
import { useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';

const REFRESH_MS = 10_000;

/** The board refreshes itself while the tab is visible and online. A refresh only re-reads; nothing is decided by it. */
export function useAutoRefresh() {
  const router = useRouter();
  const [online, setOnline] = useState(true);
  const [at, setAt] = useState<string>(() => new Date().toISOString());
  useEffect(() => {
    const tick = () => {
      if (document.visibilityState !== 'visible' || !navigator.onLine) return;
      router.refresh();
      setAt(new Date().toISOString());
    };
    const sync = () => setOnline(navigator.onLine);
    sync();
    const id = window.setInterval(tick, REFRESH_MS);
    window.addEventListener('online', sync);
    window.addEventListener('offline', sync);
    document.addEventListener('visibilitychange', tick);
    return () => {
      window.clearInterval(id);
      window.removeEventListener('online', sync);
      window.removeEventListener('offline', sync);
      document.removeEventListener('visibilitychange', tick);
    };
  }, [router]);
  return { online, at, refreshNow: () => { router.refresh(); setAt(new Date().toISOString()); } };
}
