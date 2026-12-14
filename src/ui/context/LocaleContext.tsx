import { preferredLocale } from '@/lib/locale/preferred';
import React, { createContext, useContext, useState, useEffect } from 'react';
import { Locale, translations } from '../lib/i18n';

interface LocaleContextType {
  locale: Locale;
  setLocale: (locale: Locale) => void;
  toggleLocale: () => void;
  dir: 'ltr' | 'rtl';
  t: (key: keyof typeof translations['en']) => string;
}

const LocaleContext = createContext<LocaleContextType | undefined>(undefined);

/** Booking app URLs per language: Arabic "/book", English "/en/book". The public landing pages are "/" and "/en". */
const HOME_PATH: Record<Locale, string> = { ar: '/book', en: '/en/book' };

/** `routeLocale` (set only on those two URLs) makes the URL the language: it wins over the saved choice, and switching language moves the URL. */
export const LocaleProvider: React.FC<{ children: React.ReactNode; routeLocale?: Locale }> = ({ children, routeLocale }) => {
  const [locale, setLocaleState] = useState<Locale>(routeLocale ?? 'en');

  const setLocale = (l: Locale) => {
    setLocaleState(l);
    if (routeLocale) window.history.replaceState(null, '', HOME_PATH[l]);
    try {
      localStorage.setItem('malaky_locale', l);
    } catch {}
  };

  useEffect(() => {
    try {
      const pref = preferredLocale();
      if (routeLocale) {
        // The URL is the language, but a visitor with a saved or browser-language choice is sent to the matching page.
        if (pref && pref !== routeLocale) window.location.replace(HOME_PATH[pref]);
      } else if (pref) {
        setLocaleState(pref);
      }
    } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps -- routeLocale is fixed for the life of the page
  }, []);

  const dir = locale === 'ar' ? 'rtl' : 'ltr';

  useEffect(() => {
    document.documentElement.dir = dir;
    document.documentElement.lang = locale;
  }, [dir, locale]);

  const toggleLocale = () => {
    setLocale(locale === 'en' ? 'ar' : 'en');
  };

  const t = (key: keyof typeof translations['en']): string => {
    const dict = translations[locale] || translations.en;
    return (dict as Record<string, string>)[key] || (translations.en as Record<string, string>)[key] || key;
  };

  return (
    <LocaleContext.Provider value={{ locale, setLocale, toggleLocale, dir, t }}>
      {children}
    </LocaleContext.Provider>
  );
};

export const useLocale = () => {
  const context = useContext(LocaleContext);
  if (!context) {
    throw new Error('useLocale must be used within a LocaleProvider');
  }
  return context;
};
