'use client';
import { usePathname } from 'next/navigation';
import { useEffect, useState } from 'react';
import { Button } from '@/ds/primitives/Button';
import { Modal } from '@/ds/feedback/Dialog';
import type { Lang } from '@/ds/format';
import { getSupabaseBrowser } from '@/ui/lib/real/supabaseBrowser';
import { loadMyOpenRatingsAction } from '../actions';
import { RATING_TEXT } from '../text';
import type { RateableBooking } from '../types';
import { RateCard } from './RatingsPanel';

const KEY = 'masar.rate.dismissed';
const QUIET_MS = 12 * 60 * 60 * 1000;   // "Later" hides the popup for 12 hours; the card stays on My bookings
const SKIP = /^\/(en\/)?(my-bookings|my-subscriptions|book|login|register)/;   // never interrupt a booking or sign-in flow

const recentlyDismissed = (): boolean => { try { return Date.now() - Number(localStorage.getItem(KEY) ?? 0) < QUIET_MS; } catch { return false; } };

/** Opens once when a signed-in rider has a boarded trip that is open for rating. Signed-out visitors cost no request (the session is read locally). */
export function RatingPopup() {
  const path = usePathname() ?? '/';
  const [items, setItems] = useState<RateableBooking[]>([]);
  const [open, setOpen] = useState(false);
  const [thanks, setThanks] = useState(false);
  const [lang, setLang] = useState<Lang>('ar');

  useEffect(() => {
    if (SKIP.test(path) || recentlyDismissed()) return;
    let live = true;
    (async () => {
      try {
        const { data } = await getSupabaseBrowser().auth.getSession();
        if (!data.session) return;
        const rows = await loadMyOpenRatingsAction();
        if (!live || rows.length === 0) return;
        setLang(document.documentElement.lang === 'en' ? 'en' : 'ar');
        setItems(rows); setOpen(true);
      } catch { /* no popup is better than an error on a public page */ }
    })();
    return () => { live = false; };
  }, [path]);

  const later = () => { try { localStorage.setItem(KEY, String(Date.now())); } catch { /* private window */ } setOpen(false); };
  const x = RATING_TEXT[lang];
  const current = items[0];
  const done = (id: string) => { const rest = items.filter((i) => i.bookingId !== id); setItems(rest); if (rest.length === 0) { setThanks(true); setTimeout(() => { setOpen(false); setThanks(false); }, 2500); } };

  return (
    <Modal open={open && (!!current || thanks)} onClose={later} title={x.title} subtitle={thanks ? undefined : x.hint}
      footer={thanks ? undefined : <Button type="button" variant="secondary" onClick={later}>{lang === 'ar' ? 'لاحقًا' : 'Later'}</Button>}>
      <div dir={lang === 'ar' ? 'rtl' : 'ltr'} lang={lang}>
        {thanks ? <p className="text-base text-ink-primary">{x.thanks}</p> : current ? <ul><RateCard key={current.bookingId} item={current} lang={lang} onDone={done} /></ul> : null}
      </div>
    </Modal>
  );
}
