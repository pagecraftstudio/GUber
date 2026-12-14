import type { Metadata } from 'next';
import { OG_IMAGE, type HomeLocale } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';
import { PARTNERS_COPY } from './copy';

const PATHS = { ar: '/partners', en: '/en/partners' };

export function partnersMetadata(locale: HomeLocale): Metadata {
  const c = PARTNERS_COPY[locale], site = readTenantConfig(process.env).siteUrl; // absolute: no metadataBase on this host
  const url = `${site}${PATHS[locale]}`;
  return {
    title: { absolute: c.title }, description: c.description,
    alternates: { canonical: url, languages: { 'ar-EG': `${site}${PATHS.ar}`, en: `${site}${PATHS.en}`, 'x-default': `${site}${PATHS.ar}` } },
    robots: { index: true, follow: true },
    openGraph: { type: 'website', siteName: 'MasarBus Egypt', url, title: c.title, description: c.description, locale: locale === 'ar' ? 'ar_EG' : 'en_US', images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: 'MASAR مسار' }] },
    twitter: { card: 'summary_large_image', title: c.title, description: c.description, images: [OG_IMAGE] },
  };
}
