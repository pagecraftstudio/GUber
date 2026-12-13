import type { Metadata } from 'next';
import { readTenantConfig, type TenantEnv } from '@/lib/tenant/config';

/**
 * Search/social metadata and structured data of the public marketplace home (platform host).
 * Arabic lives at "/" and English at "/en": each has its own title, description, canonical and OG locale, linked by hreflang.
 * Arabic is Egyptian colloquial (project rule). Keep claims to what the product does today.
 */
export type HomeLocale = 'ar' | 'en';
export const HOME_PATH: Record<HomeLocale, string> = { ar: '/', en: '/en' };
export const HOME_TITLE: Record<HomeLocale, string> = {
  ar: 'مسار باص مصر | احجز باصات الجامعات',
  en: 'MasarBus Egypt | Book university bus trips',
};
export const HOME_DESCRIPTION: Record<HomeLocale, string> = {
  ar: 'مسار باص مصر: دوّر واحجز رحلات واشتراكات باصات الجامعات من شركات نقل مستقلة في مصر.',
  en: 'MasarBus Egypt: search and book university bus trips and subscriptions from independent transport companies in Egypt.',
};
export const OG_IMAGE = '/brand/og/og-image-green.png'; // 1200x630
const LOGO = '/brand/png/stacked-lockup-green.png';

export function homeMetadata(env: TenantEnv, locale: HomeLocale): Metadata {
  const other: HomeLocale = locale === 'ar' ? 'en' : 'ar';
  const title = HOME_TITLE[locale];
  const description = HOME_DESCRIPTION[locale];
  return {
    title: { absolute: title },
    description,
    robots: { index: true, follow: true },
    alternates: {
      canonical: HOME_PATH[locale],
      languages: { 'ar-EG': HOME_PATH.ar, en: HOME_PATH.en, 'x-default': HOME_PATH.ar },
    },
    openGraph: {
      type: 'website', siteName: 'MasarBus Egypt', url: HOME_PATH[locale], title, description,
      locale: locale === 'ar' ? 'ar_EG' : 'en_US', alternateLocale: [other === 'ar' ? 'ar_EG' : 'en_US'],
      images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: 'MASAR مسار' }],
    },
    twitter: { card: 'summary_large_image', title, description, images: [OG_IMAGE] },
  };
}

/** Public profile URLs of the brand (https only), from SAME_AS_URLS (comma-separated). Empty until the profiles exist: sameAs is then left out. */
export function sameAsUrls(env: TenantEnv): string[] {
  return (env.SAME_AS_URLS ?? '').split(',').map((u) => u.trim()).filter((u) => { try { return new URL(u).protocol === 'https:'; } catch { return false; } }).slice(0, 10);
}

/** Organization + WebSite. sameAs only when profiles are configured; no SearchAction (search has no URL form). */
export function homeJsonLd(env: TenantEnv, locale: HomeLocale): object {
  const { siteUrl } = readTenantConfig(env);
  return {
    '@context': 'https://schema.org',
    '@graph': [
      {
        '@type': 'Organization', '@id': `${siteUrl}/#organization`, name: 'MasarBus Egypt', alternateName: ['MASAR', 'مسار', 'مسار باص مصر'], url: siteUrl,
        logo: `${siteUrl}${LOGO}`, description: HOME_DESCRIPTION[locale], areaServed: { '@type': 'Country', name: 'Egypt' },
        parentOrganization: { '@type': 'Organization', name: 'MALAKY Studio' },
        ...(sameAsUrls(env).length ? { sameAs: sameAsUrls(env) } : {}),
      },
      { '@type': 'WebSite', '@id': `${siteUrl}/#website`, name: 'MasarBus Egypt', url: siteUrl, inLanguage: ['ar', 'en'], publisher: { '@id': `${siteUrl}/#organization` } },
    ],
  };
}

/** JSON.stringify does not escape "<": do it so no string can close the script tag. */
export const jsonLdScript = (data: object): string => JSON.stringify(data).replace(/</g, '\\u003c');
