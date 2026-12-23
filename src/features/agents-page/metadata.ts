import type { Metadata } from 'next';
import { OG_IMAGE, type HomeLocale } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';
import { AGENTS_COPY } from './copy';

export const AGENTS_PATHS = { ar: '/agents', en: '/en/agents' };

export function agentsMetadata(locale: HomeLocale): Metadata {
  const c = AGENTS_COPY[locale], site = readTenantConfig(process.env).siteUrl;
  const url = `${site}${AGENTS_PATHS[locale]}`;
  return {
    title: { absolute: c.title }, description: c.description,
    alternates: { canonical: url, languages: { 'ar-EG': `${site}${AGENTS_PATHS.ar}`, en: `${site}${AGENTS_PATHS.en}`, 'x-default': `${site}${AGENTS_PATHS.ar}` } },
    robots: { index: true, follow: true },
    openGraph: { type: 'website', siteName: 'MasarBus Egypt', url, title: c.title, description: c.description, locale: locale === 'ar' ? 'ar_EG' : 'en_US', images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: 'MASAR مسار' }] },
    twitter: { card: 'summary_large_image', title: c.title, description: c.description, images: [OG_IMAGE] },
  };
}
