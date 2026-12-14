export type Loc = 'ar' | 'en';
const BOT = /bot|crawl|spider|lighthouse|headless|preview/i;

/** Saved choice first, then the browser language. null = do not auto-switch (crawlers and automated browsers keep the URL they asked for). */
export function preferredLocale(): Loc | null {
  try {
    const saved = localStorage.getItem('malaky_locale');
    if (saved === 'ar' || saved === 'en') return saved;
  } catch { /* storage blocked: fall through to the browser language */ }
  if (navigator.webdriver || BOT.test(navigator.userAgent)) return null;
  return /^ar/i.test(navigator.language) ? 'ar' : 'en';
}
