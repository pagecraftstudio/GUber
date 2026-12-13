import type { Metadata } from 'next';
import { notFound, permanentRedirect } from 'next/navigation';
import { jsonLdScript } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';
import { tenantUrl } from '@/lib/tenant/url';
import type { Lang } from '@/ds/format';
import { buildRouteCopy } from './copy';
import { getRouteTrips } from './data';
import { isBilingual, isRouteSlug, type RouteTrip } from './schema';

const decode = (s: string) => { try { return decodeURIComponent(s).toLowerCase(); } catch { return ''; } };
export const routePath = (locale: Lang, slug: string) => `${locale === 'en' ? '/en' : ''}/routes/${encodeURIComponent(slug)}`;

/** Trips of the route, or null when this URL must not exist: unknown slug, no bookable trip, or an English URL for a route whose cities are not known places (no English name to show). */
async function load(slugParam: string, locale: Lang): Promise<{ slug: string; trips: RouteTrip[] } | null> {
  const slug = decode(slugParam);
  if (!isRouteSlug(slug)) return null;
  const trips = await getRouteTrips(slug);
  if (trips.length === 0 || (locale === 'en' && !isBilingual(trips[0]!))) return null;
  return { slug, trips };
}

/** A route page exists only while a bookable trip exists on it (quality gate): otherwise 404, never a thin page. */
export async function routeMetadata(slugParam: string, locale: Lang): Promise<Metadata> {
  const hit = await load(slugParam, locale);
  if (!hit) return { robots: { index: false, follow: false } };
  const canonical = hit.trips[0]!.route_slug;
  const c = buildRouteCopy(hit.trips, locale);
  const path = routePath(locale, canonical);
  return {
    title: { absolute: c.title }, description: c.description, robots: { index: true, follow: true },
    alternates: { canonical: path, ...(isBilingual(hit.trips[0]!) ? { languages: { 'ar-EG': routePath('ar', canonical), en: routePath('en', canonical), 'x-default': routePath('ar', canonical) } } : {}) },
    openGraph: { type: 'website', siteName: 'MasarBus Egypt', url: path, title: c.title, description: c.description, locale: c.lang === 'ar' ? 'ar_EG' : 'en_US', images: [{ url: '/brand/og/og-image-green.png', width: 1200, height: 630, alt: 'MASAR مسار' }] },
    twitter: { card: 'summary_large_image', title: c.title, description: c.description, images: ['/brand/og/og-image-green.png'] },
  };
}

export async function RoutePageView({ slugParam, locale }: { slugParam: string; locale: Lang }) {
  const hit = await load(slugParam, locale);
  if (!hit) notFound();
  const canonical = hit.trips[0]!.route_slug;
  if (canonical !== hit.slug) permanentRedirect(routePath(locale, canonical)); // old name-key link -> the place-keyed page
  const { trips } = hit;
  const c = buildRouteCopy(trips, locale);
  const cfg = readTenantConfig(process.env);
  const ld = {
    '@context': 'https://schema.org',
    '@graph': [
      { '@type': 'BreadcrumbList', itemListElement: [
        { '@type': 'ListItem', position: 1, name: 'MASAR', item: cfg.siteUrl },
        { '@type': 'ListItem', position: 2, name: c.h1, item: `${cfg.siteUrl}${routePath(locale, canonical)}` } ] },
      { '@type': 'Service', name: c.h1, serviceType: 'Bus transportation', areaServed: { '@type': 'Country', name: 'Egypt' },
        provider: [...new Map(trips.map((t) => [t.company_slug, t])).values()].map((t) => ({ '@type': 'Organization', name: t.company_name, url: tenantUrl(cfg, t.company_slug) })) },
      { '@type': 'FAQPage', mainEntity: c.faq.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: f.a } })) },
    ],
  };
  return (
    <main lang={c.lang} dir={c.lang === 'ar' ? 'rtl' : 'ltr'} className="mx-auto max-w-3xl space-y-8 px-4 py-10 text-ink-primary">
      <nav aria-label="breadcrumb" className="text-sm text-ink-secondary"><a className="underline" href={locale === 'en' ? '/en' : '/'}>MASAR</a></nav>
      <h1 className="text-3xl font-bold">{c.h1}</h1>
      <p className="text-base text-ink-secondary">{c.answer}</p>
      <section className="space-y-3">
        <h2 className="text-xl font-semibold">{c.tableTitle}</h2>
        <div className="overflow-x-auto">
          <table className="w-full text-start text-base">
            <thead><tr>{c.headers.map((h) => <th key={h} scope="col" className="border-b border-line-default py-2 pe-4 text-start font-medium">{h}</th>)}</tr></thead>
            <tbody>
              {c.rows.map((r, i) => (
                <tr key={i} className="border-b border-line-default">
                  <td className="py-2 pe-4"><a className="underline" href={tenantUrl(cfg, r.companySlug)}>{r.company}</a></td>
                  <td className="py-2 pe-4">{r.when}</td>
                  <td className="py-2">{r.price}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
      <section className="space-y-3">
        <h2 className="text-xl font-semibold">{c.faqTitle}</h2>
        <dl className="space-y-4">{c.faq.map((f) => <div key={f.q}><dt className="font-medium">{f.q}</dt><dd className="text-base text-ink-secondary">{f.a}</dd></div>)}</dl>
      </section>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(ld) }} />
    </main>
  );
}
