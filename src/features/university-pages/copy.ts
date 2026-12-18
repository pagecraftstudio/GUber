import type { Lang } from '@/ds/format';
import type { UniversityHub } from './hubs';

export interface HubCopy { lang: Lang; name: string; title: string; description: string; h1: string; answer: string; tableTitle: string; headers: [string, string]; rows: { origin: string; routeSlug: string; companies: number }[]; faqTitle: string; faq: { q: string; a: string }[] }

/** Text of a university page, built only from the routes returned (no invented facts). */
export function buildHubCopy(hub: UniversityHub, lang: Lang): HubCopy {
  const ar = lang === 'ar';
  const name = ar ? hub.ar : hub.en;
  const origins = hub.origins.map((o) => (ar ? o.ar : o.en));
  const list = (xs: string[]) => new Intl.ListFormat(ar ? 'ar' : 'en', { style: 'long', type: 'conjunction' }).format(xs);
  const shown = list(origins.slice(0, 6));
  if (origins.length === 0) return noRoutes(hub, lang, name);
  return {
    lang, name,
    title: ar ? `حجز باص إلى ${name} | مسار` : `Bus to ${name} | MASAR`,
    description: ar ? `احجز باص إلى ${name} من ${shown}. قارن مواعيد وأسعار شركات النقل واحجز مكانك أونلاين على مسار.` : `Book a bus to ${name} from ${shown}. Compare departure times and prices from transport companies and reserve your seat online on MASAR.`,
    h1: ar ? `باص إلى ${name}` : `Bus to ${name}`,
    answer: ar
      ? `تقدر تحجز باص إلى ${name} أونلاين على مسار من ${shown}. الرحلات بتشغّلها شركات نقل مستقلة، ومسار منصة الحجز مش مشغّل الباصات. افتح خط من الجدول تحت عشان تشوف المواعيد والأسعار وتختار الشركة المناسبة.`
      : `You can book a bus to ${name} online on MASAR from ${shown}. The trips are run by independent transport companies, and MASAR is the booking platform, not the bus operator. Open a route in the table below to see departure times and prices and choose a company.`,
    tableTitle: ar ? `الخطوط إلى ${name}` : `Routes to ${name}`,
    headers: ar ? ['من', 'عدد الشركات'] : ['From', 'Companies'],
    rows: hub.origins.map((o) => ({ origin: ar ? o.ar : o.en, routeSlug: o.routeSlug, companies: o.companies })),
    faqTitle: ar ? 'أسئلة شائعة' : 'Common questions',
    faq: ar
      ? [
          { q: `أروح ${name} منين؟`, a: `فيه رحلات حاليًا من ${list(origins)}.` },
          { q: 'مين بيشغّل الرحلات؟', a: 'كل رحلة بتشغّلها شركة النقل اللي عرضتها. مسار منصة الحجز، مش مشغّل الباصات.' },
          { q: 'أحجز مكاني إزاي؟', a: 'افتح الخط من الجدول، اختار الشركة وادخل على موقعها، وهناك تشوف الرحلة وتحجز مكانك.' },
        ]
      : [
          { q: `Where can I travel to ${name} from?`, a: `Trips are currently listed from ${list(origins)}.` },
          { q: 'Who runs the trips?', a: 'Each trip is operated by the transport company that lists it. MASAR is the booking platform, not the bus operator.' },
          { q: 'How do I book a seat?', a: 'Open a route from the table, choose a company and open its site, where you can see the trip and book your seat.' },
        ],
  };
}

/** A university no company serves yet: says so plainly, no invented routes. The page is noindex. */
function noRoutes(hub: UniversityHub, lang: Lang, name: string): HubCopy {
  const ar = lang === 'ar';
  const answer = ar ? `لسه مفيش رحلات منشورة إلى ${name} على مسار. أول ما شركة نقل تضيف خط هتلاقيه هنا.` : `No trips to ${name} are listed on MASAR yet. When a transport company adds a route it will appear here.`;
  return {
    lang, name, title: ar ? `باص إلى ${name} | مسار` : `Bus to ${name} | MASAR`, description: answer, h1: ar ? `باص إلى ${name}` : `Bus to ${name}`, answer,
    tableTitle: '', headers: ar ? ['من', 'عدد الشركات'] : ['From', 'Companies'], rows: [],
    faqTitle: ar ? 'أسئلة شائعة' : 'Common questions',
    faq: ar
      ? [{ q: 'مين بيشغّل الرحلات؟', a: 'كل رحلة بتشغّلها شركة النقل اللي عرضتها. مسار منصة الحجز، مش مشغّل الباصات.' }]
      : [{ q: 'Who runs the trips?', a: 'Each trip is operated by the transport company that lists it. MASAR is the booking platform, not the bus operator.' }],
  };
}
