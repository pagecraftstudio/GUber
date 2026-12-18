import type { ReactNode } from 'react';
import type { Loc } from '@/lib/locale/preferred';
import { Ticket } from './Ticket';

/** Text and sample data of the walkthrough. Arabic is Egyptian colloquial: needs native review. All names, times and prices are made-up samples. */
const T = {
  ar: {
    title: 'الحجز خطوة بخطوة', sample: 'بيانات تجريبية للتوضيح',
    book: { h: 'احجز مقعد', steps: [
      ['دوّر على رحلتك', 'اكتب نقطة الانطلاق والوجهة واليوم.'],
      ['قارن واختار', 'شوف شركات النقل والمواعيد والأسعار والمقاعد المتاحة.'],
      ['حدد المقاعد والشنط', 'اختار عدد المقاعد والشنط، والحد المسموح بيظهر قدامك.'],
      ['ادفع وأكّد', 'راجع التفاصيل وكمّل الدفع حسب طريقة الشركة.'],
      ['استلم تذكرتك', 'التذكرة بالـ QR بتلاقيها في حسابك، وبتعرضها وقت الركوب.'],
    ] },
    bags: { h: 'ابعت شنط من غير سفر', steps: [
      ['اختار الرحلة', 'من صفحة الحجز اضغط «ابعت شنط بس» لو الشركة بتقبل ده.'],
      ['اكتب بيانات المرسل والمستلم', 'الأسماء وأرقام الموبايل ونقطة التسليم ونقطة الاستلام.'],
      ['الشركة بتأكد الطلب', 'هيجيلك إشعار أول ما الشركة تأكد أو ترفض.'],
    ] },
    s: { from: 'من', to: 'إلى', day: 'اليوم', search: 'ابحث', cairo: 'القاهرة', galala: 'جامعة الجلالة', sun: 'الأحد', left: 'متاح', seats: 'المقاعد', bags: 'الشنط', hint: 'لحد 2 للمقعد، وفاضل 7 شنط', total: 'الإجمالي', pay: 'تأكيد الحجز', pending: 'في انتظار الدفع', egp: 'جنيه',
      c1: 'شركة الواحة', c2: 'دلتا لاينز', c3: 'النيل للرحلات', sender: 'المرسل', receiver: 'المستلم', pickup: 'التسليم', dropoff: 'الاستلام', nasr: 'مدينة نصر', gate: 'بوابة الجامعة', nameA: 'منى أحمد', nameB: 'كريم علي', send: 'أرسل الطلب', confirmed: 'اتأكد', requested: 'اتبعت', step: 'الخطوة' },
  },
  en: {
    title: 'Booking, step by step', sample: 'Sample data for illustration',
    book: { h: 'Book a seat', steps: [
      ['Search your trip', 'Enter where you start, where you go and the day.'],
      ['Compare and choose', 'See transport companies, times, prices and seats left.'],
      ['Set seats and bags', 'Choose how many seats and bags; the allowed limit shows right there.'],
      ['Pay and confirm', 'Check the details and pay the way the company accepts.'],
      ['Get your ticket', 'Your QR ticket is in your account; show it when you board.'],
    ] },
    bags: { h: 'Send bags without travelling', steps: [
      ['Pick the trip', 'On the booking page choose "Send bags only" when the company offers it.'],
      ['Enter sender and receiver', 'Names, phone numbers, the drop-off point and the pickup point.'],
      ['The company confirms', 'You get a notice as soon as the company confirms or declines.'],
    ] },
    s: { from: 'From', to: 'To', day: 'Day', search: 'Search', cairo: 'Cairo', galala: 'Galala University', sun: 'Sun', left: 'left', seats: 'Seats', bags: 'Bags', hint: 'Up to 2 per seat, 7 bags left', total: 'Total', pay: 'Confirm booking', pending: 'Awaiting payment', egp: 'EGP',
      c1: 'Al Waha', c2: 'Delta Lines', c3: 'Nile Trips', sender: 'Sender', receiver: 'Receiver', pickup: 'Drop-off', dropoff: 'Pickup', nasr: 'Nasr City', gate: 'University gate', nameA: 'Mona Ahmed', nameB: 'Karim Ali', send: 'Send request', confirmed: 'Confirmed', requested: 'Sent', step: 'Step' },
  },
} as const;

export const Field = ({ label, value }: { label: string; value: string }) => (
  <div className="rounded-lg border border-line-default px-3 py-2"><p className="text-xs text-ink-muted">{label}</p><p className="text-sm font-medium">{value}</p></div>
);
export const Btn = ({ children }: { children: ReactNode }) => <span className="inline-block rounded-full bg-brand-green-800 px-4 py-1.5 text-sm font-semibold text-on-brand">{children}</span>;
export const Line = ({ a, b, c }: { a: string; b: string; c?: string }) => (
  <div className="flex items-center justify-between gap-2 border-b border-line-default py-1.5 text-sm last:border-0"><span className="font-medium">{a}</span><span className="tabular-nums text-ink-secondary">{b}</span>{c ? <span className="tabular-nums text-ink-muted">{c}</span> : null}</div>
);
export const Chip = ({ children, on }: { children: ReactNode; on?: boolean }) => <span className={`rounded-full px-2.5 py-0.5 text-xs font-medium ${on ? 'bg-brand-green-700 text-on-brand' : 'bg-surface-sunken text-ink-secondary'}`}>{children}</span>;

function frames(l: Loc) {
  const s = T[l].s;
  const n = (v: number) => v.toLocaleString(l === 'ar' ? 'ar-EG' : 'en-US');
  return {
    search: <div className="space-y-2"><Field label={s.from} value={s.cairo} /><Field label={s.to} value={s.galala} /><div className="flex items-end justify-between gap-2"><Field label={s.day} value={s.sun} /><Btn>{s.search}</Btn></div></div>,
    compare: <div><Line a={s.c1} b={`06:30 · ${n(180)} ${s.egp}`} c={`${n(9)} ${s.left}`} /><Line a={s.c2} b={`07:15 · ${n(165)} ${s.egp}`} c={`${n(14)} ${s.left}`} /><Line a={s.c3} b={`08:00 · ${n(190)} ${s.egp}`} c={`${n(3)} ${s.left}`} /></div>,
    options: <div className="space-y-2"><div className="grid grid-cols-2 gap-2"><Field label={s.seats} value={n(1)} /><Field label={s.bags} value={n(2)} /></div><p className="text-xs text-ink-secondary">{s.hint}</p><Line a={s.total} b={`${n(180)} ${s.egp}`} /></div>,
    pay: <div className="space-y-2"><Line a={`${s.c1} · 06:30`} b={`${n(180)} ${s.egp}`} /><div className="flex items-center justify-between"><Chip>{s.pending}</Chip><Btn>{s.pay}</Btn></div></div>,
    bagForm: <div className="space-y-2"><Field label={s.sender} value={`${s.nameA} · 010…`} /><Field label={s.receiver} value={`${s.nameB} · 011…`} /><div className="grid grid-cols-2 gap-2"><Field label={s.pickup} value={s.nasr} /><Field label={s.dropoff} value={s.gate} /></div></div>,
    bagPick: <div className="space-y-2"><Line a={`${s.c1} · 06:30`} b={`${n(9)} ${s.left}`} /><span className="inline-block rounded-full border-2 border-brand-green-800 px-3 py-1 text-sm font-semibold">{l === 'ar' ? 'ابعت شنط بس' : 'Send bags only'}</span></div>,
    bagDone: <div className="space-y-2"><div className="flex items-center gap-2"><Chip>{s.requested}</Chip><span aria-hidden className="h-px flex-1 bg-line-strong" /><Chip on>{s.confirmed}</Chip></div><Line a={`${n(2)} ${s.bags}`} b={`${s.nameA} → ${s.nameB}`} /></div>,
  };
}

export function Step({ i, total, title, text, children, label }: { i: number; total: number; title: string; text: string; children: ReactNode; label: string }) {
  return (
    <li className="flex flex-col gap-3">
      <div className="flex-1 rounded-ds-lg border border-line-default bg-surface-card p-4 shadow-sm" aria-hidden>{children}</div>
      <div className="flex items-start gap-3">
        <span aria-hidden className={`mt-0.5 flex size-7 shrink-0 items-center justify-center rounded-full border-2 border-brand-green-700 text-sm font-semibold tabular-nums ${i === total - 1 ? 'bg-brand-green-700 text-on-brand' : 'bg-surface-page'}`}>{i + 1}</span>
        <div><h4 className="text-lg font-semibold"><span className="sr-only">{label} {i + 1}: </span>{title}</h4><p className="text-base leading-relaxed text-ink-secondary">{text}</p></div>
      </div>
    </li>
  );
}

/** "How booking works": the booking flow and the bag-only request drawn in code with sample data (no screenshots, no real customers). */
export function Workflow({ locale }: { locale: Loc }) {
  const t = T[locale], f = frames(locale);
  const book = [f.search, f.compare, f.options, f.pay, <div key="t" className="-m-4 flex justify-center bg-scene-sky p-3"><div className="w-full origin-top scale-90"><Ticket locale={locale} /></div></div>];
  const bags = [f.bagPick, f.bagForm, f.bagDone];
  return (
    <section className="mx-auto max-w-5xl space-y-14 px-4 py-16" aria-labelledby="workflow-h">
      <div className="space-y-1"><h2 id="workflow-h" className="text-2xl font-semibold">{t.title}</h2><p className="text-sm text-ink-muted">{t.sample}</p></div>
      {([['book', t.book, book], ['bags', t.bags, bags]] as const).map(([k, flow, shots]) => (
        <div key={k} className="space-y-6">
          <h3 className="text-xl font-semibold">{flow.h}</h3>
          <ol className={`grid gap-8 sm:grid-cols-2 lg:grid-cols-3`}>
            {flow.steps.map(([title, text], i) => <Step key={title} i={i} total={flow.steps.length} title={title} text={text} label={t.s.step}>{shots[i]}</Step>)}
          </ol>
        </div>
      ))}
    </section>
  );
}
