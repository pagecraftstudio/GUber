import type { Loc } from '@/lib/locale/preferred';

const T = {
  ar: { company: 'شركة الواحة للنقل', from: 'القاهرة', to: 'جامعة الجلالة', time: '06:30 ص', date: 'الأحد', seat: 'مقعد', gate: 'محطة الركوب', gateName: 'مدينة نصر', sample: 'تذكرة تجريبية' },
  en: { company: 'Al Waha Transport', from: 'Cairo', to: 'Galala University', time: '06:30 AM', date: 'Sunday', seat: 'Seat', gate: 'Pickup', gateName: 'Nasr City', sample: 'Sample ticket' },
};
// A fixed 7x7 pattern, so the server and the browser draw the same squares.
const QR = '1110111011010110010101110010111010100110101101101';

/** What MASAR hands the student: a boarding ticket with a perforated stub and a QR code. Sample data, labelled as such. */
export function Ticket({ locale }: { locale: Loc }) {
  const t = T[locale];
  return (
    <figure className="w-full max-w-md text-paper-ink">
      <div className="relative flex overflow-hidden rounded-ds-lg bg-paper shadow-lg">
        <div className="flex-1 space-y-4 p-5">
          <p className="text-sm text-paper-ink/70">{t.company}</p>
          <div className="flex items-center gap-3 text-xl font-semibold">
            <span>{t.from}</span>
            <span aria-hidden className="relative h-0.5 flex-1 bg-paper-ink/30 before:absolute before:-top-[3px] before:start-0 before:size-2 before:rounded-full before:bg-paper-ink after:absolute after:-top-[3px] after:end-0 after:size-2 after:rounded-full after:bg-brand-green-700" />
            <span>{t.to}</span>
          </div>
          <dl className="grid grid-cols-3 gap-3 text-sm">
            <div><dt className="text-paper-ink/70">{t.date}</dt><dd className="text-lg font-medium tabular-nums">{t.time}</dd></div>
            <div><dt className="text-paper-ink/70">{t.gate}</dt><dd className="text-lg font-medium">{t.gateName}</dd></div>
            <div><dt className="text-paper-ink/70">{t.seat}</dt><dd className="text-lg font-medium tabular-nums">12</dd></div>
          </dl>
        </div>
        <div aria-hidden className="relative flex w-28 flex-col items-center justify-center border-s-2 border-dashed border-paper-ink/25 p-4">
          <span className="absolute -top-3 -start-3 size-6 rounded-full bg-scene-sky" />
          <span className="absolute -bottom-3 -start-3 size-6 rounded-full bg-scene-sky" />
          <div className="grid grid-cols-7 gap-px">
            {QR.split('').map((b, i) => <span key={i} className={`size-2.5 ${b === '1' ? 'bg-paper-ink' : 'bg-transparent'}`} />)}
          </div>
        </div>
      </div>
      <figcaption className="mt-2 text-sm text-paper-ink/70">{t.sample}</figcaption>
    </figure>
  );
}
