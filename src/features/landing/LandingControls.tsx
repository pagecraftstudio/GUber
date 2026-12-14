'use client';
import { useEffect, useState } from 'react';
import { preferredLocale, type Loc } from '@/lib/locale/preferred';
import { getSupabaseBrowser } from '@/ui/lib/real/supabaseBrowser';
import type { LandingCopy } from './copy';

const RING = 'focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-on-brand';
const save = (k: string, v: string) => { try { localStorage.setItem(k, v); } catch { /* storage blocked: the choice lasts for this page only */ } };

export interface PagePaths { ar: string; en: string }

/** Header controls on the green band: language, light/dark, sign in or account, book. Also moves a visitor to the page in their language. */
export function LandingControls({ locale, c, paths }: { locale: Loc; c: LandingCopy; paths: PagePaths }) {
  const [signedIn, setSignedIn] = useState(false);
  const [dark, setDark] = useState(false);

  useEffect(() => {
    const pref = preferredLocale();
    if (pref && pref !== locale) window.location.replace(paths[pref]);
    setDark(document.documentElement.classList.contains('dark'));
    getSupabaseBrowser().auth.getSession().then(({ data }) => setSignedIn(!!data.session)).catch(() => {});
  }, [locale, paths]);

  const flipTheme = () => {
    const next = !dark;
    document.documentElement.classList.toggle('dark', next);
    document.documentElement.setAttribute('data-theme', next ? 'dark' : 'light');
    save('malaky_theme_mode', next ? 'dark' : 'light');
    setDark(next);
  };

  return (
    <nav aria-label="MASAR" className="flex items-center gap-3 text-base sm:gap-4">
      <a className={`underline-offset-4 hover:underline ${RING}`} href={paths[locale === 'ar' ? 'en' : 'ar']} lang={locale === 'ar' ? 'en' : 'ar'} onClick={() => save('malaky_locale', locale === 'ar' ? 'en' : 'ar')}>{c.langLabel}</a>
      <button type="button" onClick={flipTheme} aria-pressed={dark} aria-label={c.themeLabel} className={`rounded-ds-sm px-1 hover:underline ${RING}`}>{dark ? c.themeLight : c.themeDark}</button>
      <a className={`underline-offset-4 hover:underline ${RING}`} href={signedIn ? '/continue?area=1' : '/login'}>{signedIn ? c.account : c.login}</a>
      <a className={`rounded-ds-md bg-brand-mint-500 px-4 py-2 font-medium text-brand-green-900 hover:bg-on-brand ${RING}`} href={c.bookHref}>{c.book}</a>
    </nav>
  );
}
