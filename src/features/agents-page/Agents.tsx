import { RING, RING_DARK, SiteFooter, SiteHeader, contactInfo, whatsappUrl } from '@/features/landing/Chrome';
import { Scene } from '@/features/landing/Scene';
import { copyFor } from '@/features/landing/copy';
import { jsonLdScript, type HomeLocale } from '@/lib/seo/home';
import { readTenantConfig } from '@/lib/tenant/config';
import { AGENTS_COPY } from './copy';
import { AGENTS_PATHS as PATHS } from './metadata';

/** /agents and /en/agents: what a sales agent gets and how to start. Same shell as /partners. Agent accounts are created by MALAKY, so the only action is to contact us. */
export function Agents({ locale }: { locale: HomeLocale }) {
  const c = AGENTS_COPY[locale], shell = copyFor(locale);
  const { email, phone } = contactInfo();
  const site = readTenantConfig(process.env).siteUrl;
  const ld = {
    '@context': 'https://schema.org',
    '@graph': [
      { '@type': 'BreadcrumbList', itemListElement: [{ '@type': 'ListItem', position: 1, name: 'MASAR', item: site }, { '@type': 'ListItem', position: 2, name: c.h1, item: `${site}${PATHS[locale]}` }] },
      { '@type': 'WebPage', name: c.title, description: c.description, url: `${site}${PATHS[locale]}`, inLanguage: locale, about: { '@type': 'Service', name: c.h1, areaServed: { '@type': 'Country', name: 'Egypt' }, provider: { '@id': `${site}/#organization` } } },
    ],
  };
  const cta = 'rounded-full px-7 py-3 text-lg font-semibold';
  return (
    <div lang={locale} dir={locale === 'ar' ? 'rtl' : 'ltr'} className="min-h-screen bg-surface-page text-ink-primary">
      <SiteHeader locale={locale} c={shell} paths={PATHS} />
      <main>
        <section className="relative isolate bg-scene-sky text-brand-green-900">
          <div className="absolute inset-x-0 bottom-0 -z-10 h-[300px] overflow-hidden"><Scene /></div>
          <div className="mx-auto max-w-5xl space-y-6 px-4 pt-12 pb-40 lg:pt-20 lg:pb-64">
            <h1 className="max-w-3xl text-3xl font-semibold leading-tight sm:text-4xl lg:text-5xl">{c.h1}</h1>
            <p className="max-w-2xl text-lg leading-relaxed text-brand-green-900/80">{c.intro}</p>
            {phone || email ? <a className={`inline-block bg-brand-green-900 text-on-brand hover:bg-brand-green-800 ${cta} ${RING_DARK}`} {...(phone ? { href: whatsappUrl(phone, c.waMessage), target: '_blank', rel: 'noopener noreferrer' } : { href: `mailto:${email}` })}>{phone ? c.contactCta : email}</a> : null}
          </div>
        </section>

        <section className="mx-auto max-w-5xl px-4 py-14">
          <h2 className="text-2xl font-semibold">{c.featuresTitle}</h2>
          <ul className="mt-6 grid gap-x-10 sm:grid-cols-2">
            {c.features.map((f) => <li key={f} className="border-t border-line-default py-4 text-lg leading-relaxed text-ink-secondary">{f}</li>)}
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
