import { HomeCoverage } from '@/components/seo/HomeCoverage';
import { homeFaqJsonLd } from '@/lib/seo/home-content';
import { homeJsonLd, jsonLdScript, type HomeLocale } from '@/lib/seo/home';
import { copyFor } from './copy';
import { RING_DARK, SiteFooter, SiteHeader } from './Chrome';
import { Scene } from './Scene';
import { Ticket } from './Ticket';
import { Workflow } from './Workflow';


/** The public home: what MASAR is, two clear doors (book / for companies), how it works, FAQ. Server-rendered, one language per URL ("/" Arabic, "/en" English). */
export function Landing({ locale }: { locale: HomeLocale }) {
  const c = copyFor(locale);
  return (
    <div lang={locale} dir={locale === 'ar' ? 'rtl' : 'ltr'} className="min-h-screen bg-surface-page text-ink-primary">
      <SiteHeader locale={locale} c={c} paths={{ ar: '/', en: '/en' }} />

      <main>
        <section className="relative isolate bg-scene-sky text-brand-green-900">
          <div className="absolute inset-x-0 bottom-0 -z-10 h-[300px] overflow-hidden"><Scene /></div>
          <div className="mx-auto grid max-w-5xl items-center gap-10 px-4 pt-12 pb-20 lg:grid-cols-2 lg:pt-20 lg:pb-72">
            <div className="space-y-6">
              <h1 className="text-3xl font-semibold leading-tight sm:text-4xl lg:text-5xl">{c.h1}</h1>
              <p className="max-w-xl text-lg leading-relaxed text-brand-green-900/80">{c.intro}</p>
              <div className="flex flex-wrap gap-3 pt-2">
                <a className={`rounded-full bg-brand-green-900 px-7 py-3 text-lg font-semibold text-on-brand hover:bg-brand-green-800 ${RING_DARK}`} href={c.bookHref}>{c.book}</a>
                <a className={`rounded-full border-2 border-brand-green-900 px-7 py-2.5 text-lg font-semibold hover:bg-brand-green-900/10 ${RING_DARK}`} href="/partners">{c.companies}</a>
              </div>
              <p className="text-base text-brand-green-900/70">{c.bookHint}</p>
            </div>
            <div className="relative z-10 flex justify-center lg:translate-y-28 lg:justify-end"><Ticket locale={locale} /></div>
          </div>
        </section>

        <section className="mx-auto grid max-w-5xl gap-8 px-4 py-16 lg:grid-cols-[1fr_1.4fr] lg:pt-36">
          <h2 className="text-2xl font-semibold">{c.stepsTitle}</h2>
          <ol className="relative space-y-8 ps-10">
            <span aria-hidden className="absolute inset-y-2 start-[11px] border-s-2 border-dashed border-line-strong" />
            {c.steps.map((s, i) => (
              <li key={s} className="relative text-lg leading-relaxed text-ink-secondary">
                <span aria-hidden className={`absolute -start-10 top-1.5 size-6 rounded-full border-2 border-brand-green-700 ${i === c.steps.length - 1 ? 'bg-brand-green-700' : 'bg-surface-page'}`} />
                {s}
              </li>
            ))}
          </ol>
        </section>

        <Workflow locale={locale} />

        <HomeCoverage first={locale} only={locale} />

        <section className="bg-surface-sunken">
          <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-6 px-4 py-12">
            <div className="max-w-xl space-y-2">
              <h2 className="text-2xl font-semibold">{c.businessTitle}</h2>
              <p className="text-lg text-ink-secondary">{c.businessText}</p>
            </div>
            <a className="rounded-full bg-action px-7 py-3 text-lg font-semibold text-on-action hover:opacity-90 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-focus" href="/partners">{c.contact}</a>
          </div>
          <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-6 border-t border-line-default px-4 py-10">
            <p className="max-w-xl text-lg text-ink-secondary">{c.agentsText}</p>
            <a className="rounded-full border-2 border-brand-green-900 px-7 py-2.5 text-lg font-semibold hover:bg-brand-green-900/10 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-focus" href={locale === 'ar' ? '/agents' : '/en/agents'}>{c.agents}</a>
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
