import { HomeCoverage } from '@/components/seo/HomeCoverage';
import { homeFaqJsonLd } from '@/lib/seo/home-content';
import { homeJsonLd, jsonLdScript, type HomeLocale } from '@/lib/seo/home';
import { copyFor } from './copy';
import { RING, SiteFooter, SiteHeader } from './Chrome';


/** The public home: what MASAR is, two clear doors (book / for companies), how it works, FAQ. Server-rendered, one language per URL ("/" Arabic, "/en" English). */
export function Landing({ locale }: { locale: HomeLocale }) {
  const c = copyFor(locale);
  return (
    <div lang={locale} dir={locale === 'ar' ? 'rtl' : 'ltr'} className="min-h-screen bg-surface-page text-ink-primary">
      <SiteHeader locale={locale} c={c} paths={{ ar: '/', en: '/en' }} />

      <main>
        <section className="bg-brand-green-900 text-on-brand">
          <div className="mx-auto grid max-w-5xl items-center gap-10 px-4 pb-16 pt-10 lg:grid-cols-[1.2fr_1fr] lg:pb-24 lg:pt-16">
            <div className="space-y-6">
              <h1 className="text-3xl font-bold leading-tight sm:text-4xl lg:text-5xl">{c.h1}</h1>
              <p className="max-w-xl text-lg leading-relaxed text-on-brand/80">{c.intro}</p>
              <div className="flex flex-wrap gap-3 pt-2">
                <a className={`rounded-ds-md bg-brand-mint-500 px-6 py-3 text-lg font-semibold text-brand-green-900 hover:bg-on-brand ${RING}`} href={c.bookHref}>{c.book}</a>
                <a className={`rounded-ds-md border border-on-brand/40 px-6 py-3 text-lg font-medium hover:bg-on-brand/10 ${RING}`} href="/partners">{c.companies}</a>
              </div>
              <p className="text-base text-on-brand/60">{c.bookHint}</p>
            </div>
            <div aria-hidden="true" className="rounded-ds-xl border border-on-brand/15 bg-on-brand/5 p-6">
              <p className="text-base text-on-brand/60">{c.tripLabel}</p>
              <ol className="relative mt-5 space-y-9 ps-8">
                <span className="absolute inset-y-2 start-[7px] w-0.5 origin-top bg-brand-mint-500/70 motion-safe:animate-[route-draw_900ms_var(--ease-ds)_both]" />
                {c.stops.map((s, i) => (
                  <li key={s} className="relative text-xl font-medium">
                    <span className={`absolute -start-8 top-1.5 size-4 rounded-full border-2 border-brand-mint-500 ${i === c.stops.length - 1 ? 'bg-brand-mint-500' : 'bg-brand-green-900'}`} />
                    {s}
                  </li>
                ))}
              </ol>
              <p className="mt-7 border-t border-on-brand/15 pt-4 text-base text-on-brand/70">{c.tripFoot}</p>
            </div>
          </div>
        </section>

        <section className="mx-auto max-w-5xl px-4 py-14">
          <h2 className="text-2xl font-semibold">{c.stepsTitle}</h2>
          <ol className="mt-8 grid gap-6 sm:grid-cols-3">
            {c.steps.map((s, i) => (
              <li key={s} className="space-y-3">
                <span className="flex size-10 items-center justify-center rounded-full bg-action text-lg font-semibold text-on-action">{i + 1}</span>
                <p className="text-lg leading-relaxed text-ink-secondary">{s}</p>
              </li>
            ))}
          </ol>
        </section>

        <HomeCoverage first={locale} only={locale} />

        <section className="bg-surface-sunken">
          <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-6 px-4 py-12">
            <div className="max-w-xl space-y-2">
              <h2 className="text-2xl font-semibold">{c.businessTitle}</h2>
              <p className="text-lg text-ink-secondary">{c.businessText}</p>
            </div>
            <a className="rounded-ds-md bg-action px-6 py-3 text-lg font-semibold text-on-action hover:opacity-90 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-focus" href="/partners">{c.contact}</a>
          </div>
        </section>

        <section className="mx-auto max-w-3xl px-4 py-14">
          <h2 className="text-2xl font-semibold">{c.faqTitle}</h2>
          <div className="mt-6 divide-y divide-line-default border-y border-line-default">
            {c.faq.map((f) => (
              <details key={f.q} className="group py-4">
                <summary className="cursor-pointer list-none text-lg font-medium focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-focus [&::-webkit-details-marker]:hidden">{f.q}</summary>
                <p className="mt-3 text-lg leading-relaxed text-ink-secondary">{f.a}</p>
              </details>
            ))}
          </div>
        </section>
      </main>

      <SiteFooter c={c} />

      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(homeJsonLd(process.env, locale)) }} />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(homeFaqJsonLd(locale)) }} />
    </div>
  );
}
