import type { Metadata } from 'next';
import { PARTNERS_COPY } from '@/features/partners/copy';
import { jsonLdScript, OG_IMAGE } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';

/** Public page for transport companies, both languages in one document (like /privacy: the marketplace language is a client choice). Arabic first, as on the home. */
export const dynamic = 'force-dynamic'; // the contact email and phone come from the environment

export async function generateMetadata(): Promise<Metadata> {
  const ar = PARTNERS_COPY.ar, en = PARTNERS_COPY.en;
  const url = `${readTenantConfig(process.env).siteUrl}/partners`; // absolute: no metadataBase on this host
  return {
    title: { absolute: ar.title }, description: ar.description,
    alternates: { canonical: url }, robots: { index: true, follow: true },
    openGraph: { type: 'website', siteName: 'MasarBus Egypt', url, title: ar.title, description: ar.description, locale: 'ar_EG', alternateLocale: ['en_US'], images: [{ url: OG_IMAGE, width: 1200, height: 630, alt: 'MASAR مسار' }] },
    twitter: { card: 'summary_large_image', title: en.title, description: en.description, images: [OG_IMAGE] },
  };
}

const PHONE = /^\+?[0-9 ]{8,16}$/;
const EMAIL = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;

export default function PartnersPage() {
  const cfg = readTenantConfig(process.env);
  const contact = EMAIL.test(process.env.PARTNER_CONTACT_EMAIL ?? '') ? process.env.PARTNER_CONTACT_EMAIL! : null;
  const phone = PHONE.test(process.env.PARTNER_CONTACT_PHONE ?? '') ? process.env.PARTNER_CONTACT_PHONE!.trim() : null;
  const ld = {
    '@context': 'https://schema.org',
    '@graph': [
      { '@type': 'BreadcrumbList', itemListElement: [{ '@type': 'ListItem', position: 1, name: 'MASAR', item: cfg.siteUrl }, { '@type': 'ListItem', position: 2, name: PARTNERS_COPY.en.h1, item: `${cfg.siteUrl}/partners` }] },
      { '@type': 'SoftwareApplication', name: 'MasarBus Egypt', alternateName: ['MASAR', 'مسار', 'مسار باص مصر'], applicationCategory: 'BusinessApplication', operatingSystem: 'Web', url: `${cfg.siteUrl}/partners`,
        description: PARTNERS_COPY.en.description, featureList: PARTNERS_COPY.en.features, inLanguage: ['ar', 'en'], areaServed: { '@type': 'Country', name: 'Egypt' }, provider: { '@id': `${cfg.siteUrl}/#organization` } },
    ],
  };
  return (
    <main className="mx-auto max-w-3xl space-y-12 px-4 py-10 text-ink-primary">
      {(['ar', 'en'] as const).map((l) => {
        const c = PARTNERS_COPY[l];
        return (
          <article key={l} lang={l} dir={l === 'ar' ? 'rtl' : 'ltr'} className="space-y-5">
            <h1 className="text-3xl font-bold">{c.h1}</h1>
            <p className="text-base text-ink-secondary">{c.intro}</p>
            <h2 className="text-xl font-semibold">{c.featuresTitle}</h2>
            <ul className="list-disc space-y-1 ps-6 text-base text-ink-secondary">{c.features.map((f) => <li key={f}>{f}</li>)}</ul>
            <h2 className="text-xl font-semibold">{c.stepsTitle}</h2>
            <ol className="list-decimal space-y-1 ps-6 text-base text-ink-secondary">{c.steps.map((s) => <li key={s}>{s}</li>)}</ol>
            {contact || phone ? (
              <>
                <h2 className="text-xl font-semibold">{c.contactTitle}</h2>
                <p className="text-base text-ink-secondary">{c.contactText}{contact ? <> <a className="underline" href={`mailto:${contact}`}>{c.contactCta}: {contact}</a></> : null}{phone ? <> <a className="underline" href={`tel:${phone.replace(/ /g, '')}`} dir="ltr">{phone}</a></> : null}</p>
              </>
            ) : null}
          </article>
        );
      })}
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(ld) }} />
    </main>
  );
}
