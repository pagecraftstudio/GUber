import type { Metadata } from 'next';
import { readTenantConfig, type TenantEnv } from '@/lib/tenant/config';

/**
 * Search/social metadata and structured data of the public marketplace home (platform host).
 * The marketplace language is a browser choice, so the server cannot pick one: title and description carry both languages.
 * Arabic is Egyptian colloquial (project rule). Keep claims to what the product does today.
 */
export const HOME_TITLE = 'MASAR مسار | Book university bus trips in Egypt';
export const HOME_DESCRIPTION =
  'Search and book university bus trips and subscriptions from independent transport companies in Egypt. دوّر واحجز رحلات واشتراكات باصات الجامعات من شركات نقل مستقلة في مصر.';
const OG_IMAGE = '/brand/og/og-image-green.png'; // 1200x630
const LOGO = '/brand/png/stacked-lockup-green.png';

export function homeMetadata(env: TenantEnv): Metadata {
  const { siteUrl } = readTenantConfig(env);
  return {
    metadataBase: new URL(siteUrl),
    title: { absolute: HOME_TITLE },
    description: HOME_DESCRIPTION,
    robots: { index: true, follow: true },
    alternates: { canonical: '/' },
    openGraph: {
      type: 'website', siteName: 'MASAR', url: '/', title: HOME_TITLE, description: HOME_DESCRIPTION,
      locale: 'ar_EG', alternateLocale: ['en_US'],
      images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: 'MASAR مسار' }],
    },
    twitter: { card: 'summary_large_image', title: HOME_TITLE, description: HOME_DESCRIPTION, images: [OG_IMAGE] },
  };
}

/** Organization + WebSite. No sameAs yet (profiles are created off-site first) and no SearchAction (search has no URL form). */
export function homeJsonLd(env: TenantEnv): object {
  const { siteUrl } = readTenantConfig(env);
  return {
    '@context': 'https://schema.org',
    '@graph': [
      {
        '@type': 'Organization', '@id': `${siteUrl}/#organization`, name: 'MASAR', alternateName: 'مسار', url: siteUrl,
        logo: `${siteUrl}${LOGO}`, description: HOME_DESCRIPTION, areaServed: { '@type': 'Country', name: 'Egypt' },
      },
      { '@type': 'WebSite', '@id': `${siteUrl}/#website`, name: 'MASAR', url: siteUrl, inLanguage: ['ar', 'en'], publisher: { '@id': `${siteUrl}/#organization` } },
    ],
  };
}

/** JSON.stringify does not escape "<": do it so no string can close the script tag. */
export const jsonLdScript = (data: object): string => JSON.stringify(data).replace(/</g, '\\u003c');
