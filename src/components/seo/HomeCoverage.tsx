import { getCoverage } from '@/features/home/coverage';
import { getRouteList } from '@/features/route-pages/data';
import { routeLang } from '@/features/route-pages/copy';
import { readTenantConfig } from '@/lib/tenant/config';
import { tenantUrl } from '@/lib/tenant/url';

const T = {
  en: { h: 'Companies and routes available now', to: 'to', from: 'from' },
  ar: { h: 'الشركات والخطوط المتاحة دلوقتي', to: 'إلى', from: 'من' },
} as const;

/** Real, current listings as server-rendered text (and links to each company's site). Renders nothing when there is none. */
export async function HomeCoverage({ first = 'ar' }: { first?: 'ar' | 'en' }) {
  const [rows, routes] = await Promise.all([getCoverage(), getRouteList()]);
  if (rows.length === 0) return null;
  const cfg = readTenantConfig(process.env);
  return (
    <div className="mx-auto max-w-3xl space-y-10 px-4 pb-12 text-ink-primary">
      {(first === 'ar' ? (['ar', 'en'] as const) : (['en', 'ar'] as const)).map((l) => (
        <section key={l} lang={l} dir={l === 'ar' ? 'rtl' : 'ltr'} className="space-y-3">
          <h2 className="text-xl font-semibold">{T[l].h}</h2>
          <ul className="space-y-1 text-base text-ink-secondary">
            {rows.map((r) => (
              <li key={`${r.company_slug}|${r.origin_name}|${r.destination_name}`}>
                <a className="underline" href={tenantUrl(cfg, r.company_slug)}>{r.company_name}</a>
                {`: ${r.origin_name} ${T[l].to} ${r.destination_name}, ${T[l].from} ${Number(r.lowest_price)} ${r.currency}`}
              </li>
            ))}
          </ul>
          {routes.length > 0 ? (
            <ul className="flex flex-wrap gap-x-4 gap-y-1 pt-2 text-base">
              {routes.slice(0, 20).map((r) => {
                const ar = routeLang(r.origin_name, r.destination_name) === 'ar';
                return <li key={r.slug}><a className="underline" href={`/routes/${encodeURIComponent(r.slug)}`}>{ar ? `${r.origin_name} إلى ${r.destination_name}` : `${r.origin_name} to ${r.destination_name}`}</a></li>;
              })}
            </ul>
          ) : null}
        </section>
      ))}
    </div>
  );
}
