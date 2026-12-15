import { HeaderLogo } from '@/ds/brand/HeaderLogo';
import type { Loc } from '@/lib/locale/preferred';
import { copyFor } from './copy';
import { LandingControls, type PagePaths } from './LandingControls';

const EMAIL = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;
const PHONE = /^\+?[0-9 ]{8,16}$/;
export function contactInfo() {
  const e = process.env.PARTNER_CONTACT_EMAIL ?? '', p = process.env.PARTNER_CONTACT_PHONE ?? '';
  return { email: EMAIL.test(e) ? e : null, phone: PHONE.test(p) ? p.trim() : null };
}
export const RING = 'focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-on-brand';
export const RING_DARK = 'focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-green-900';
type C = ReturnType<typeof copyFor>;

/** Green band shared by the public pages (landing, partners): logo, language, light/dark, account, book. */
export function SiteHeader({ locale, c, paths }: { locale: Loc; c: C; paths: PagePaths }) {
  return (
    <header className="bg-brand-green-900 text-on-brand">
      <div className="mx-auto flex max-w-5xl items-center justify-between gap-4 px-4 py-3">
        <a href={locale === 'ar' ? '/' : '/en'} className={`rounded-ds-sm ${RING}`}><HeaderLogo /></a>
        <LandingControls locale={locale} c={c} paths={paths} />
      </div>
    </header>
  );
}

export function SiteFooter({ c }: { c: C }) {
  const { email, phone } = contactInfo();
  return (
    <footer className="border-t border-line-default">
      <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-3 px-4 py-6 text-base text-ink-secondary">
        <span>© 2026 MASAR · {c.credit}</span>
        {email || phone ? (
          <span>{c.contact}: {email ? <a className="underline" href={`mailto:${email}`}>{email}</a> : null}{email && phone ? ' · ' : null}{phone ? <a className="underline" dir="ltr" href={`tel:${phone.replace(/\s/g, '')}`}>{phone}</a> : null}</span>
        ) : null}
      </div>
    </footer>
  );
}
