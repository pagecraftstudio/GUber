import type { MetadataRoute } from 'next';
import { getRouteList } from '@/features/route-pages/data';
import { isBilingual, type RouteListItem } from '@/features/route-pages/schema';
import { universityHubs } from '@/features/university-pages/hubs';
import { readTenantConfig } from '@/lib/tenant/config';

/** Platform host sitemap: the public marketplace pages plus one page per route that has service now. Tenant sites publish their own sitemap on their own host. */
export function platformSitemap(env: Record<string, string | undefined>, routes: RouteListItem[] = []): MetadataRoute.Sitemap {
  const cfg = readTenantConfig(env);
  if (cfg.mode === 'path') return [];
  const ar = cfg.siteUrl, en = `${cfg.siteUrl}/en`;
  const alternates = { languages: { 'ar-EG': ar, en, 'x-default': ar } };   // each language version lists both, as Google expects
  return [
    { url: ar, alternates }, { url: en, alternates }, { url: `${cfg.siteUrl}/partners`, alternates: { languages: { 'ar-EG': `${cfg.siteUrl}/partners`, en: `${cfg.siteUrl}/en/partners` } } }, { url: `${cfg.siteUrl}/en/partners`, alternates: { languages: { 'ar-EG': `${cfg.siteUrl}/partners`, en: `${cfg.siteUrl}/en/partners` } } }, ...['/agents', '/en/agents'].map((u) => ({ url: `${cfg.siteUrl}${u}`, alternates: { languages: { 'ar-EG': `${cfg.siteUrl}/agents`, en: `${cfg.siteUrl}/en/agents` } } })), { url: `${cfg.siteUrl}/privacy` },
    ...universityHubs(routes).flatMap((h) => {
      const a = `${cfg.siteUrl}/universities/${h.slug}`, e = `${cfg.siteUrl}/en/universities/${h.slug}`, languages = { 'ar-EG': a, en: e, 'x-default': a };
      return [{ url: a, alternates: { languages } }, { url: e, alternates: { languages } }];
    }),
    ...routes.flatMap((r) => {
      const a = `${cfg.siteUrl}/routes/${encodeURIComponent(r.slug)}`, e = `${cfg.siteUrl}/en/routes/${encodeURIComponent(r.slug)}`;
      if (!isBilingual(r)) return [{ url: a }];
      const languages = { 'ar-EG': a, en: e, 'x-default': a };
      return [{ url: a, alternates: { languages } }, { url: e, alternates: { languages } }];
    }),
  ];
}

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  const cfg = readTenantConfig(process.env);
  return platformSitemap(process.env, cfg.mode === 'path' ? [] : await getRouteList());
}
