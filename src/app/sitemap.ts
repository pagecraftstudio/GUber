import type { MetadataRoute } from 'next';
import { readTenantConfig } from '@/lib/tenant/config';

/** Platform host sitemap: only the public marketplace pages. Tenant sites publish their own sitemap on their own host. */
export function platformSitemap(env: Record<string, string | undefined>): MetadataRoute.Sitemap {
  const cfg = readTenantConfig(env);
  if (cfg.mode === 'path') return [];
  return ['/', '/privacy'].map((p) => ({ url: `${cfg.siteUrl}${p === '/' ? '' : p}` }));
}

export default function sitemap(): MetadataRoute.Sitemap { return platformSitemap(process.env); }
