import type { MetadataRoute } from 'next';
import { readTenantConfig } from '@/lib/tenant/config';

/** Platform host sitemap: only the public marketplace pages. Tenant sites publish their own sitemap on their own host. */
export function platformSitemap(env: Record<string, string | undefined>): MetadataRoute.Sitemap {
  const cfg = readTenantConfig(env);
  if (cfg.mode === 'path') return [];
  const ar = cfg.siteUrl, en = `${cfg.siteUrl}/en`;
  const alternates = { languages: { 'ar-EG': ar, en, 'x-default': ar } };   // each language version lists both, as Google expects
  return [{ url: ar, alternates }, { url: en, alternates }, { url: `${cfg.siteUrl}/privacy` }];
}

export default function sitemap(): MetadataRoute.Sitemap { return platformSitemap(process.env); }
