import type { ReactNode } from 'react';
import { Btn, Chip, Field, Line, Step } from '@/features/landing/Workflow';
import type { HomeLocale } from '@/lib/seo/home';

/** "What you will see": the company dashboard and the driver page drawn in code with sample data. Only shows what a company has today. Arabic is Egyptian colloquial: needs native review. */
const T = {
  ar: {
    title: 'اللي هتشوفه جوه مسار', sample: 'بيانات تجريبية للتوضيح', step: 'الخطوة',
    dash: { h: 'لوحة الشركة', steps: [
      ['ضيف الخط ومحطاته', 'حدد نقطة الانطلاق والوصول وترتيب المحطات في الطريق.'],
      ['جدول الرحلات', 'اختار الباص والسواق والميعاد والسعر وعدد المقاعد والشنط.'],
      ['تابع الحجوزات', 'شوف كل حجز وعدد المقاعد والشنط وحالته، ومفيش رحلة بتتباع أكتر من سعتها.'],
    ] },
    drv: { h: 'صفحة السواق', steps: [
      ['رحلات اليوم', 'السواق بيشوف رحلاته المعينة له بس، من غير باقي بيانات الشركة.'],
      ['امسح تذكرة الراكب', 'مسح الـ QR بيأكد الركوب ويمنع تكرار استخدام التذكرة.'],
    ] },
    s: { route: 'الخط', from: 'من', to: 'إلى', cairo: 'القاهرة', galala: 'جامعة الجلالة', stops: 'المحطات', stopA: 'مدينة نصر', stopB: 'الطريق الدائري', bus: 'الباص', driver: 'السواق', time: 'الميعاد', price: 'السعر', seatsN: 'المقاعد', bagsN: 'الشنط', save: 'حفظ الرحلة', egp: 'جنيه', confirmed: 'مؤكد', pending: 'في الانتظار', seats: 'مقعد', bags: 'شنط', today: 'رحلات اليوم', trip1: 'القاهرة ← جامعة الجلالة', trip2: 'جامعة الجلالة ← القاهرة', boarded: 'ركبوا', scan: 'امسح التذكرة', valid: 'تذكرة سليمة · مقعد 12', n1: 'منى أحمد', n2: 'كريم علي', n3: 'ياسمين حسن', busName: 'باص 14 · 50 مقعد', drvName: 'محمود سعيد' },
  },
  en: {
    title: 'What you will see inside MASAR', sample: 'Sample data for illustration', step: 'Step',
    dash: { h: 'The company dashboard', steps: [
      ['Add the route and its stops', 'Set where it starts, where it ends and the order of stops on the way.'],
      ['Schedule trips', 'Pick the bus, the driver, the time, the price, and the seats and bags allowed.'],
      ['Follow the bookings', 'See each booking with its seats, bags and status; a trip is never sold beyond its capacity.'],
    ] },
    drv: { h: 'The driver page', steps: [
      ['Today\'s trips', 'A driver sees only the trips assigned to them, not the rest of the company\'s data.'],
      ['Scan the passenger ticket', 'Scanning the QR confirms boarding and stops a ticket from being used twice.'],
    ] },
    s: { route: 'Route', from: 'From', to: 'To', cairo: 'Cairo', galala: 'Galala University', stops: 'Stops', stopA: 'Nasr City', stopB: 'Ring Road', bus: 'Bus', driver: 'Driver', time: 'Time', price: 'Price', seatsN: 'Seats', bagsN: 'Bags', save: 'Save trip', egp: 'EGP', confirmed: 'Confirmed', pending: 'Pending', seats: 'seats', bags: 'bags', today: 'Today\'s trips', trip1: 'Cairo → Galala University', trip2: 'Galala University → Cairo', boarded: 'boarded', scan: 'Scan ticket', valid: 'Valid ticket · Seat 12', n1: 'Mona Ahmed', n2: 'Karim Ali', n3: 'Yasmin Hassan', busName: 'Bus 14 · 50 seats', drvName: 'Mahmoud Said' },
  },
} as const;

export function PartnersWorkflow({ locale }: { locale: HomeLocale }) {
  const t = T[locale], s = t.s;
  const n = (v: number) => v.toLocaleString(locale === 'ar' ? 'ar-EG' : 'en-US');
  const dash: ReactNode[] = [
    <div key="a" className="space-y-2"><div className="grid grid-cols-2 gap-2"><Field label={s.from} value={s.cairo} /><Field label={s.to} value={s.galala} /></div><Line a={`1 · ${s.stopA}`} b="05:45" /><Line a={`2 · ${s.stopB}`} b="06:05" /></div>,
    <div key="b" className="space-y-2"><div className="grid grid-cols-2 gap-2"><Field label={s.bus} value={s.busName} /><Field label={s.driver} value={s.drvName} /></div><div className="grid grid-cols-3 gap-2"><Field label={s.time} value="06:30" /><Field label={s.price} value={`${n(180)} ${s.egp}`} /><Field label={s.bagsN} value={`${n(2)} / ${n(1)}`} /></div><Btn>{s.save}</Btn></div>,
    <div key="c"><Line a={s.n1} b={`${n(1)} ${s.seats} · ${n(2)} ${s.bags}`} c={s.confirmed} /><Line a={s.n2} b={`${n(2)} ${s.seats}`} c={s.confirmed} /><Line a={s.n3} b={`${n(1)} ${s.seats} · ${n(1)} ${s.bags}`} c={s.pending} /></div>,
  ];
  const drv: ReactNode[] = [
    <div key="d"><Line a={s.trip1} b="06:30" c={`${n(38)}/${n(50)}`} /><Line a={s.trip2} b="16:00" c={`${n(41)}/${n(50)}`} /></div>,
    <div key="e" className="space-y-2"><div className="flex items-center justify-between"><span className="text-sm text-ink-secondary">{n(24)} {s.boarded}</span><Chip on>{s.confirmed}</Chip></div><Field label={s.scan} value={s.valid} /><Btn>{s.scan}</Btn></div>,
  ];
  return (
    <section className="mx-auto max-w-5xl space-y-14 px-4 py-16" aria-labelledby="pw-h">
      <div className="space-y-1"><h2 id="pw-h" className="text-2xl font-semibold">{t.title}</h2><p className="text-sm text-ink-muted">{t.sample}</p></div>
      {([['dash', t.dash, dash], ['drv', t.drv, drv]] as const).map(([k, flow, shots]) => (
        <div key={k} className="space-y-6">
          <h3 className="text-xl font-semibold">{flow.h}</h3>
          <ol className="grid gap-8 sm:grid-cols-2 lg:grid-cols-3">
            {flow.steps.map(([title, text], i) => <Step key={title} i={i} total={flow.steps.length} title={title} text={text} label={t.step}>{shots[i]}</Step>)}
          </ol>
        </div>
      ))}
    </section>
  );
}
