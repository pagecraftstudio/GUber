import { RING, RING_DARK, SiteFooter, SiteHeader, contactInfo, whatsappUrl } from '@/features/landing/Chrome';
import { Scene } from '@/features/landing/Scene';
import { MockSite } from './MockSite';
import { PartnersWorkflow } from './PartnersWorkflow';
import { copyFor } from '@/features/landing/copy';
import { jsonLdScript, type HomeLocale } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';
import { PARTNERS_COPY } from './copy';

const PATHS = { ar: '/partners', en: '/en/partners' };

/** /partners and /en/partners: what a bus company gets and how to start. One language per URL, same shell as the landing. */
export function Partners({ locale }: { locale: HomeLocale }) {
  const c = PARTNERS_COPY[locale], shell = copyFor(locale);
  const { email, phone } = contactInfo();
  const site = readTenantConfig(process.env).siteUrl;
  const ld = {
    '@context': 'https://schema.org',
    '@graph': [
      { '@type': 'BreadcrumbList', itemListElement: [{ '@type': 'ListItem', position: 1, name: 'MASAR', item: site }, { '@type': 'ListItem', position: 2, name: c.h1, item: `${site}${PATHS[locale]}` }] },
      { '@type': 'SoftwareApplication', name: 'MasarBus Egypt', alternateName: ['MASAR', 'مسار', 'مسار باص مصر'], applicationCategory: 'BusinessApplication', operatingSystem: 'Web', url: `${site}${PATHS[locale]}`,
        description: c.description, featureList: c.features, inLanguage: locale, areaServed: { '@type': 'Country', name: 'Egypt' }, provider: { '@id': `${site}/#organization` } },
    ],
  };
  const cta = 'rounded-full px-7 py-3 text-lg font-semibold';
  return (
    <div lang={locale} dir={locale === 'ar' ? 'rtl' : 'ltr'} className="min-h-screen bg-surface-page text-ink-primary">
      <SiteHeader locale={locale} c={shell} paths={PATHS} />
      <main>
        <section className="relative isolate bg-scene-sky text-brand-green-900">
          <div className="absolute inset-x-0 bottom-0 -z-10 h-[300px] overflow-hidden"><Scene /></div>
          <div className="mx-auto grid max-w-5xl items-center gap-10 px-4 pt-12 pb-20 lg:grid-cols-2 lg:pt-20 lg:pb-72">
            <div className="space-y-6">
              <h1 className="text-3xl font-semibold leading-tight sm:text-4xl lg:text-5xl">{c.h1}</h1>
              <p className="max-w-xl text-lg leading-relaxed text-brand-green-900/80">{c.intro}</p>
              {phone || email ? <a className={`inline-block bg-brand-green-900 text-on-brand hover:bg-brand-green-800 ${cta} ${RING_DARK}`} {...(phone ? { href: whatsappUrl(phone, c.waMessage), target: '_blank', rel: 'noopener noreferrer' } : { href: `mailto:${email}` })}>{phone ? c.contactCta : email}</a> : null}
            </div>
            <div className="relative z-10 flex justify-center lg:translate-y-28 lg:justify-end"><MockSite locale={locale} /></div>
          </div>
        </section>

        <section className="mx-auto max-w-5xl px-4 py-14 lg:pt-32">
          <h2 className="text-2xl font-semibold">{c.featuresTitle}</h2>
          <ul className="mt-6 grid gap-x-10 sm:grid-cols-2">
            {c.features.map((f) => <li key={f} className="border-t border-line-default py-4 text-lg leading-relaxed text-ink-secondary">{f}</li>)}
          </ul>
        </section>

        <PartnersWorkflow locale={locale} />

        <section className="mx-auto max-w-5xl px-4 py-14">
          <h2 className="text-2xl font-semibold">{c.financeTitle}</h2>
          <p className="mt-3 max-w-2xl text-lg leading-relaxed text-ink-secondary">{c.financeIntro}</p>
          <ul className="mt-6 grid gap-x-10 sm:grid-cols-2">
            {c.finance.map((f) => <li key={f} className="border-t border-line-default py-4 text-lg leading-relaxed text-ink-secondary">{f}</li>)}
          </ul>
        </section>

        <section className="bg-surface-sunken">
          <div className="mx-auto max-w-5xl px-4 py-14">
            <h2 className="text-2xl font-semibold">{c.stepsTitle}</h2>
            <ol className="mt-8 grid gap-6 sm:grid-cols-3">
              {c.steps.map((s, i) => (
                <li key={s} className="space-y-3">
                  <span className="flex size-10 items-center justify-center rounded-full bg-action text-lg font-semibold text-on-action">{i + 1}</span>
                  <p className="text-lg leading-relaxed text-ink-secondary">{s}</p>
                </li>
              ))}
            </ol>
          </div>
        </section>

        {email || phone ? (
          <section className="bg-brand-green-900 text-on-brand">
            <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-6 px-4 py-12">
              <div className="space-y-2">
                <h2 className="text-2xl font-semibold">{c.contactTitle}</h2>
                <p className="text-lg text-on-brand/80">{c.contactText}</p>
              </div>
              <div className="flex flex-wrap gap-3">
                {phone ? <a className={`bg-brand-mint-500 text-brand-green-900 hover:bg-on-brand ${cta} ${RING}`} dir="ltr" href={whatsappUrl(phone, c.waMessage)} target="_blank" rel="noopener noreferrer">{c.contactCta} · {phone}</a> : null}
                {email ? <a className={`border border-on-brand/40 hover:bg-on-brand/10 ${cta} ${RING}`} href={`mailto:${email}`}>{email}</a> : null}
              </div>
            </div>
          </section>
        ) : null}
      </main>
      <SiteFooter c={shell} />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(ld) }} />
    </div>
  );
}
