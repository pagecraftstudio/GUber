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
    <nav aria-label="MASAR" className="flex items-center gap-2 text-base sm:gap-3">
      <div className="inline-flex h-10 items-center rounded-full border border-on-brand/35">
        <a className={`inline-flex h-full items-center rounded-s-full px-3.5 hover:bg-on-brand/10 ${RING}`} href={paths[locale === 'ar' ? 'en' : 'ar']} lang={locale === 'ar' ? 'en' : 'ar'} onClick={() => save('malaky_locale', locale === 'ar' ? 'en' : 'ar')}>{c.langLabel}</a>
        <span aria-hidden className="h-5 w-px bg-on-brand/35" />
        <button type="button" onClick={flipTheme} aria-pressed={dark} aria-label={c.themeLabel} title={dark ? c.themeLight : c.themeDark} className={`inline-flex h-full w-10 items-center justify-center rounded-e-full text-lg hover:bg-on-brand/10 ${RING}`}><span aria-hidden>{dark ? '☀' : '☾'}</span></button>
      </div>
      <a className={`inline-flex h-10 items-center whitespace-nowrap rounded-full px-3 font-medium hover:bg-on-brand/10 sm:px-4 ${RING}`} href={signedIn ? '/continue?area=1' : '/login'}>{signedIn ? c.account : c.login}</a>
      <a className={`inline-flex h-10 items-center whitespace-nowrap rounded-full bg-brand-mint-500 px-4 font-semibold sm:px-5 text-brand-green-900 hover:bg-on-brand ${RING}`} href={c.bookHref}>{c.book}</a>
    </nav>
  );
}
