import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { readTenantConfig } from '@/lib/tenant/config';
import { tenantHref, tenantUrl } from '@/lib/tenant/url';
import { resolveTenantBySlug, type ResolvedTenant } from '@/lib/tenant/resolve';
import { getEnv } from '@/lib/env';
import { AnalyticsRoot } from '@/components/analytics/AnalyticsRoot';
import { platformUrl } from '@/lib/tenant/url';
import { getPublicSite } from './data';
import { needsTrips } from './Sections';
import { findPage, SiteView, type SiteLinks } from './SiteView';
import { DEFAULT_SITE_LOCALE, parseLocale, pick, type SiteLocale } from './text';
import { getSiteTrips, type SiteTrip } from './trips-data';
import { getSitePlans } from './plans-data';
import { jsonLdScript } from '@/lib/seo/home';
import { fallbackDescription, shareImage, siteJsonLd } from './seo';
import { getFastTrips } from '@/features/fast-trips/data';
import type { FastTripRow } from '@/features/fast-trips/schema';
import { needsPlans, type SitePlan } from './plans';
import { getSiteRating } from './rating-data';
import type { SiteRating } from './SiteRatingBadge';

type SearchParams = Record<string, string | string[] | undefined>;
const localeFrom = (sp: SearchParams): SiteLocale => parseLocale(Array.isArray(sp.lang) ? sp.lang[0] : sp.lang) ?? DEFAULT_SITE_LOCALE;
const pagePath = (pageSlug: string | null) => (pageSlug ? `/${pageSlug}` : '/');

/** Both languages have real text (not a fallback copy of the other one), so a separate URL per language is worth indexing. */
const bothLanguages = (v: { ar?: string | null; en?: string | null } | null | undefined): boolean => !!(v?.ar?.trim() && v?.en?.trim());

export async function siteMetadata(slug: string, pageSlug: string | null, sp: SearchParams): Promise<Metadata> {
  const data = await getPublicSite(slug);
  if (!data) return { robots: { index: false, follow: false } };
  const cfg = readTenantConfig(process.env);
  const page = findPage(data.site.pages, pageSlug);
  const st = data.site.settings;
  // A language is its own URL ("?lang=en"; Arabic, the default, is the plain URL) only when the site actually has text in both.
  // Otherwise ?lang=en would be a copy of the Arabic page, so it canonicalises to the plain URL.
  const translated = bothLanguages(page?.title) || bothLanguages(st.site_title);
  const locale = translated ? localeFrom(sp) : DEFAULT_SITE_LOCALE;
  const siteTitle = pick(st.site_title, locale) || data.company.name;
  const pageTitle = pick(page?.seo_title, locale) || pick(page?.title, locale);
  const title = pageTitle && pageSlug !== null ? `${pageTitle} · ${siteTitle}` : siteTitle;
  const description = pick(page?.seo_description, locale) || pick(st.meta_description, locale) || fallbackDescription(page, locale);
  // Path mode: the platform host is not the tenant's brand, nothing under /s/ is indexed (also sent as X-Robots-Tag, headers.ts).
  const indexable = cfg.mode === 'subdomain';
  const image = shareImage(data, page, getEnv().NEXT_PUBLIC_SUPABASE_URL);
  const urlFor = (l: SiteLocale) => tenantUrl(cfg, data.company.slug, pagePath(pageSlug)) + (l === DEFAULT_SITE_LOCALE ? '' : `?lang=${l}`);
  return {
    title: { absolute: title },
    ...(description ? { description } : {}),
    robots: indexable ? { index: true, follow: true } : { index: false, follow: false },
    openGraph: {
      type: 'website', siteName: pick(st.site_title, locale) || data.company.name, url: urlFor(locale), title,
      ...(description ? { description } : {}), locale: locale === 'ar' ? 'ar_EG' : 'en_US',
      ...(image ? { images: [{ url: image.url, ...(image.width ? { width: image.width, height: image.height } : {}) }] } : {}),
    },
    twitter: { card: image ? 'summary_large_image' : 'summary', title, ...(description ? { description } : {}), ...(image ? { images: [image.url] } : {}) },
    alternates: {
      canonical: urlFor(locale),
      ...(translated ? { languages: { ar: urlFor('ar'), en: urlFor('en'), 'x-default': urlFor(DEFAULT_SITE_LOCALE) } } : {}),
    },
  };
}

export async function renderSitePage(slug: string, pageSlug: string | null, sp: SearchParams) {
  const data = await getPublicSite(slug);
  if (!data) notFound();                                 // unknown / suspended / unpublished: one indistinguishable answer
  const page = findPage(data.site.pages, pageSlug);
  if (!page) notFound();

  const locale = localeFrom(sp);
  const cfg = readTenantConfig(process.env);
  const env = getEnv();
  // The tenant is resolved at most once per render, however many parts need its id (trips, plans, rating).
  let tenantOnce: Promise<ResolvedTenant | null> | undefined;
  const tenantOf = () => (tenantOnce ??= resolveTenantBySlug(slug));
  let trips: SiteTrip[] = [];
  if (needsTrips(data.site)) {
    const tenant = await tenantOf();
    if (!tenant) notFound();
    trips = await getSiteTrips(tenant.companyId);
  }
  let plans: SitePlan[] = [];
  if (needsPlans(data.site.pages.map((p) => p.sections))) {
    const tenant = await tenantOf();
    if (!tenant) notFound();
    plans = await getSitePlans(tenant.companyId);
  }
  // Fast trips (home page only). Like the rating, they never block the page: any failure, including resolving the tenant, just means no section.
  let fastTrips: FastTripRow[] = [];
  if (pageSlug === null) {
    try {
      const tenant = await tenantOf();
      if (tenant) fastTrips = await getFastTrips(tenant.companyId);
    } catch { fastTrips = []; }
  }
  // The rating never blocks the page: any failure (including resolving the tenant) just means no badge.
  let rating: SiteRating | null = null;
  try {
    const tenant = await tenantOf();
    rating = tenant ? await getSiteRating(tenant.companyId) : null;
  } catch { rating = null; }
  const cs = data.company.slug;
  const links: SiteLinks = {
    home: () => tenantHref(cfg, cs, '/'),
    page: (p) => tenantHref(cfg, cs, `/${p}`),
    lang: (p, l) => `${tenantHref(cfg, cs, pagePath(p))}?lang=${l}`,
  };
  return (
    <>
      <SiteView data={data} page={page} pageSlug={pageSlug} locale={locale} supabaseUrl={env.NEXT_PUBLIC_SUPABASE_URL} trips={trips} plans={plans} fastTrips={fastTrips} links={links} rating={rating} track />
      {/* Consent banner + page views for THIS site (P10). Consent is per host, so a visitor is asked here too. The privacy notice lives on the platform host in both tenant modes. */}
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(siteJsonLd({ data, page, pageSlug, locale, supabaseUrl: env.NEXT_PUBLIC_SUPABASE_URL, homeUrl: tenantUrl(cfg, cs, '/'), pageUrl: tenantUrl(cfg, cs, pagePath(pageSlug)) })) }} />
      <AnalyticsRoot site locale={locale} privacyHref={platformUrl(cfg, '/privacy')} />
    </>
  );
}
