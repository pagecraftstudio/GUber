import { HOME_COPY, type HomeLocale } from '@/lib/seo/home-content';

const order = (first: HomeLocale): HomeLocale[] => (first === 'ar' ? ['ar', 'en'] : ['en', 'ar']);

const PARTNERS = { ar: 'شركة نقل؟ شوف مسار لشركات النقل', en: 'A transport company? See MASAR for bus companies' } as const;

/** Server-rendered, visible text for crawlers and visitors. Both languages, each with its own lang/dir (language is a client choice on this page). */
export function HomeIntro({ first = 'ar' }: { first?: HomeLocale }) {
  return (
    <div className="mx-auto max-w-3xl space-y-12 px-4 py-12 text-ink-primary">
      {order(first).map((locale) => {
        const c = HOME_COPY[locale];
        return (
          <section key={locale} lang={locale} dir={locale === 'ar' ? 'rtl' : 'ltr'} className="space-y-6">
            <h2 className="text-2xl font-semibold">{c.h1}</h2>
            <p className="text-base text-ink-secondary">{c.intro}</p>
            <h3 className="text-lg font-semibold">{c.stepsTitle}</h3>
            <ol className="list-decimal space-y-1 ps-6 text-base text-ink-secondary">
              {c.steps.map((s) => <li key={s}>{s}</li>)}
            </ol>
            <h3 className="text-lg font-semibold">{c.faqTitle}</h3>
            <dl className="space-y-4">
              {c.faq.map((f) => (
                <div key={f.q}>
                  <dt className="font-medium">{f.q}</dt>
                  <dd className="text-base text-ink-secondary">{f.a}</dd>
                </div>
              ))}
            </dl>
            <p className="text-base"><a className="underline" href="/partners">{PARTNERS[locale]}</a></p>
          </section>
        );
      })}
    </div>
  );
}
