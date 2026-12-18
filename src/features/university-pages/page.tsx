import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import type { Lang } from '@/ds/format';
import { routePath } from '@/features/route-pages/page';
import { getRouteListOrThrow } from '@/features/route-pages/data';
import { jsonLdScript, OG_IMAGE } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';
import { getUniversityPlace } from './data';
import { buildHubCopy } from './copy';
import { UNIVERSITY_SLUG_RE, universityHubs, type UniversityHub } from './hubs';

export const universityPath = (locale: Lang, slug: string) => `${locale === 'en' ? '/en' : ''}/universities/${encodeURIComponent(slug)}`;

/** The hub, or null when this URL must not exist: unknown university. No route with service now is still a page (noindex, empty origins). A database error throws (error page, not a false 404). */
async function load(slugParam: string): Promise<UniversityHub | null> {
  let slug: string;
  try { slug = decodeURIComponent(slugParam).toLowerCase(); } catch { return null; }
  if (!UNIVERSITY_SLUG_RE.test(slug) || slug.length > 100) return null;
  const withRoutes = universityHubs(await getRouteListOrThrow()).find((h) => h.slug === slug);
  if (withRoutes) return withRoutes;
  const u = await getUniversityPlace(slug);
  return u ? { slug: u.slug, ar: u.ar, en: u.en, origins: [] } : null;
}

export async function universityMetadata(slugParam: string, locale: Lang): Promise<Metadata> {
  const hub = await load(slugParam);
  if (!hub) return { robots: { index: false, follow: false } };
  const c = buildHubCopy(hub, locale), path = universityPath(locale, hub.slug);
  return {
    title: { absolute: c.title }, description: c.description, robots: { index: hub.origins.length > 0, follow: true },   // a university with no route yet stays out of Google (thin page)
    alternates: { canonical: path, languages: { 'ar-EG': universityPath('ar', hub.slug), en: universityPath('en', hub.slug), 'x-default': universityPath('ar', hub.slug) } },
    openGraph: { type: 'website', siteName: 'MasarBus Egypt', url: path, title: c.title, description: c.description, locale: locale === 'ar' ? 'ar_EG' : 'en_US', images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: 'MASAR مسار' }] },
    twitter: { card: 'summary_large_image', title: c.title, description: c.description, images: [OG_IMAGE] },
  };
}

export async function UniversityPageView({ slugParam, locale }: { slugParam: string; locale: Lang }) {
  const hub = await load(slugParam);
  if (!hub) notFound();
  const c = buildHubCopy(hub, locale);
  const cfg = readTenantConfig(process.env);
  const ld = {
    '@context': 'https://schema.org',
    '@graph': [
      { '@type': 'BreadcrumbList', itemListElement: [
        { '@type': 'ListItem', position: 1, name: 'MASAR', item: cfg.siteUrl },
        { '@type': 'ListItem', position: 2, name: c.h1, item: `${cfg.siteUrl}${universityPath(locale, hub.slug)}` } ] },
      { '@type': 'FAQPage', mainEntity: c.faq.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: f.a } })) },
    ],
  };
  return (
    <main lang={c.lang} dir={c.lang === 'ar' ? 'rtl' : 'ltr'} className="mx-auto max-w-3xl space-y-8 px-4 py-10 text-ink-primary">
      <nav aria-label="breadcrumb" className="text-sm text-ink-secondary"><a className="underline" href={locale === 'en' ? '/en' : '/'}>MASAR</a></nav>
      <h1 className="text-3xl font-bold">{c.h1}</h1>
      <p className="text-base text-ink-secondary">{c.answer}</p>
      {c.rows.length > 0 ? <section className="space-y-3">
        <h2 className="text-xl font-semibold">{c.tableTitle}</h2>
        <div className="overflow-x-auto">
          <table className="w-full text-start text-base">
            <thead><tr>{c.headers.map((h) => <th key={h} scope="col" className="border-b border-line-default py-2 pe-4 text-start font-medium">{h}</th>)}</tr></thead>
            <tbody>
              {c.rows.map((r) => (
                <tr key={r.routeSlug} className="border-b border-line-default">
                  <td className="py-2 pe-4"><a className="underline" href={routePath(locale, r.routeSlug)}>{r.origin}</a></td>
                  <td className="py-2">{r.companies}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section> : null}
      <section className="space-y-3">
        <h2 className="text-xl font-semibold">{c.faqTitle}</h2>
        <dl className="space-y-4">{c.faq.map((f) => <div key={f.q}><dt className="font-medium">{f.q}</dt><dd className="text-base text-ink-secondary">{f.a}</dd></div>)}</dl>
      </section>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(ld) }} />
    </main>
  );
}
