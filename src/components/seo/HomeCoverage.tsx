import Image from 'next/image';
import { formatMoney } from '@/ds/format';
import { pillClass } from '@/ds/primitives/button-class';
import { getCoverage, logoUrl } from '@/features/home/coverage';
import { getRouteList } from '@/features/route-pages/data';
import { routeLang } from '@/features/route-pages/copy';
import { isBilingual } from '@/features/route-pages/schema';
import { universityHubs } from '@/features/university-pages/hubs';
import { readTenantConfig } from '@/lib/tenant/config';
import { tenantUrl } from '@/lib/tenant/url';

const T = {
  en: { h: 'Companies and routes available now', to: 'to', from: 'From', hubs: 'Universities', routes: 'Popular routes' },
  ar: { h: 'الشركات والخطوط المتاحة دلوقتي', to: 'إلى', from: 'من', hubs: 'الجامعات', routes: 'خطوط شائعة' },
} as const;

/** Real, current listings as server-rendered text and links (a card per company line, pills for universities and routes). Renders nothing when there is none. */
export async function HomeCoverage({ first = 'ar', only }: { first?: 'ar' | 'en'; only?: 'ar' | 'en' }) {
  const [rows, routes] = await Promise.all([getCoverage(), getRouteList()]);
  if (rows.length === 0) return null;
  const cfg = readTenantConfig(process.env);
  const hubs = universityHubs(routes);
  const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL ?? '';
  return (
    <div className="mx-auto max-w-5xl space-y-16 px-4 pb-16 text-ink-primary">
      {(only ? [only] : first === 'ar' ? (['ar', 'en'] as const) : (['en', 'ar'] as const)).map((l) => (
        <section key={l} lang={l} dir={l === 'ar' ? 'rtl' : 'ltr'} className="space-y-8">
          <h2 className="text-2xl font-semibold">{T[l].h}</h2>
          <ul className="grid gap-4 md:grid-cols-2">
            {rows.map((r) => (
              <li key={`${r.company_slug}|${r.origin_name}|${r.destination_name}`} className="relative flex flex-col gap-5 rounded-ds-md border border-line-default bg-surface-card p-5 transition-colors duration-(--duration-ds-feedback) ease-ds hover:border-line-strong has-[a:focus-visible]:outline-2 has-[a:focus-visible]:outline-offset-2 has-[a:focus-visible]:outline-focus">
                <div className="flex items-center gap-3">
                  {logoUrl(supabaseUrl, r.logo_path)
                    ? <Image src={logoUrl(supabaseUrl, r.logo_path) as string} alt="" width={32} height={32} className="size-8 shrink-0 rounded-ds-sm border border-line-default bg-surface-card object-contain" />
                    : <span aria-hidden className="flex size-8 shrink-0 items-center justify-center rounded-ds-sm bg-brand-green-900 text-sm font-medium text-on-brand">{Array.from(r.company_name.trim())[0]}</span>}
                  <a className="truncate text-base font-medium text-ink-primary no-underline after:absolute after:inset-0 after:content-[''] focus-visible:outline-none" href={tenantUrl(cfg, r.company_slug)}>{r.company_name}</a>
                </div>
                <div className="flex items-center gap-3 text-lg font-medium">
                  <span className="truncate">{r.origin_name}</span>
                  <span className="sr-only">{T[l].to}</span>
                  <span aria-hidden className="flex min-w-8 flex-1 items-center"><span className="size-2.5 rounded-full border-2 border-brand-green-700" /><span className="h-px flex-1 bg-line-strong" /><span className="size-2.5 rounded-full bg-brand-green-700" /></span>
                  <span className="truncate">{r.destination_name}</span>
                </div>
                <p className="text-base text-ink-secondary">{T[l].from} <span className="font-medium tabular-nums text-ink-primary">{formatMoney(Number(r.lowest_price), r.currency, l)}</span></p>
              </li>
            ))}
          </ul>
          {hubs.length > 0 ? (
            <div className="space-y-3">
              <h3 className="text-lg font-medium text-ink-secondary">{T[l].hubs}</h3>
              <ul className="flex flex-wrap gap-2">
                {hubs.map((h) => <li key={h.slug}><a className={pillClass()} href={`${l === 'en' ? '/en' : ''}/universities/${h.slug}`}>{l === 'ar' ? `باص إلى ${h.ar}` : `Bus to ${h.en}`}</a></li>)}
              </ul>
            </div>
          ) : null}
          {routes.length > 0 ? (
            <div className="space-y-3">
              <h3 className="text-lg font-medium text-ink-secondary">{T[l].routes}</h3>
              <ul className="flex flex-wrap gap-2">
                {routes.slice(0, 20).map((r) => {
                  const bi = isBilingual(r);
                  const ar = bi ? l === 'ar' : routeLang(r.origin_name, r.destination_name) === 'ar';
                  const from = bi ? (l === 'ar' ? r.origin_ar : r.origin_en) : r.origin_name, to = bi ? (l === 'ar' ? r.destination_ar : r.destination_en) : r.destination_name;
                  return <li key={r.slug}><a className={pillClass()} href={`${bi && l === 'en' ? '/en' : ''}/routes/${encodeURIComponent(r.slug)}`}>{ar ? `${from} إلى ${to}` : `${from} to ${to}`}</a></li>;
                })}
              </ul>
            </div>
          ) : null}
        </section>
      ))}
    </div>
  );
}
