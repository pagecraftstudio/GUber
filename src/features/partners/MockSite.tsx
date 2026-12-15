import type { Loc } from '@/lib/locale/preferred';

const T = {
  ar: { url: 'alwaha.masarbus.com', name: 'شركة الواحة للنقل', rows: [['القاهرة ← جامعة الجلالة', '06:30 ص', '180'], ['الجيزة ← جامعة الجلالة', '07:00 ص', '190'], ['القاهرة ← العين السخنة', '05:45 م', '150']], cur: 'ج.م', book: 'احجز', sample: 'مثال لموقع شركة' },
  en: { url: 'alwaha.masarbus.com', name: 'Al Waha Transport', rows: [['Cairo → Galala University', '6:30 AM', '180'], ['Giza → Galala University', '7:00 AM', '190'], ['Cairo → Ain Sokhna', '5:45 PM', '150']], cur: 'EGP', book: 'Book', sample: 'Example company site' },
};

/** A company's own booking page, drawn the way a customer sees it. Fictional company and prices. */
export function MockSite({ locale }: { locale: Loc }) {
  const t = T[locale];
  return (
    <figure className="w-full max-w-md text-paper-ink">
      <div aria-hidden className="overflow-hidden rounded-ds-lg bg-paper shadow-lg">
        <div className="flex items-center gap-2 border-b border-paper-ink/15 px-4 py-2.5">
          <span className="size-2.5 rounded-full bg-paper-ink/25" /><span className="size-2.5 rounded-full bg-paper-ink/25" /><span className="size-2.5 rounded-full bg-paper-ink/25" />
          <span dir="ltr" className="ms-2 flex-1 rounded-full bg-paper-ink/8 px-3 py-0.5 text-xs text-paper-ink/70">{t.url}</span>
        </div>
        <div className="space-y-3 p-4">
          <p className="text-lg font-semibold">{t.name}</p>
          <ul className="divide-y divide-paper-ink/12">
            {t.rows.map(([route, time, price]) => (
              <li key={route} className="flex items-center gap-3 py-3 text-sm">
                <span className="flex-1 font-medium">{route}</span>
                <span className="tabular-nums text-paper-ink/70">{time}</span>
                <span className="tabular-nums">{price} {t.cur}</span>
                <span className="rounded-full bg-brand-green-900 px-3 py-1 text-xs font-medium text-on-brand">{t.book}</span>
              </li>
            ))}
          </ul>
        </div>
      </div>
      <figcaption className="mt-2 text-sm text-paper-ink/70">{t.sample}</figcaption>
    </figure>
  );
}
