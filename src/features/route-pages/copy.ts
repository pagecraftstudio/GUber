import { formatDate, formatMoney, formatTime, type Lang } from '@/ds/format';
import { isBilingual, type RouteTrip } from './schema';

/** The page language follows the script of the stored city names: Arabic letters give an Arabic page, otherwise English. */
export const routeLang = (origin: string, destination: string): Lang => (/[؀-ۿ]/.test(origin + destination) ? 'ar' : 'en');

export interface RouteTable { company: string; companySlug: string; when: string; price: string }
export interface RouteCopy { lang: Lang; origin: string; destination: string; title: string; description: string; answer: string; h1: string; tableTitle: string; headers: [string, string, string]; rows: RouteTable[]; faqTitle: string; faq: { q: string; a: string }[] }

/** Text of a route page, built only from the trips returned (no invented facts). `rows` must be non-empty. */
export function buildRouteCopy(trips: RouteTrip[], locale?: Lang): RouteCopy {
  const first = trips[0]!;
  const both = isBilingual(first) && locale !== undefined; // known places have both spellings, so the page language is the URL's language
  const origin = both ? (locale === 'ar' ? first.origin_ar! : first.origin_en!) : first.origin_name.trim();
  const destination = both ? (locale === 'ar' ? first.destination_ar! : first.destination_en!) : first.destination_name.trim();
  const lang = both ? locale : routeLang(origin, destination);
  const companies = [...new Set(trips.map((t) => t.company_name))];
  const currencies = new Set(trips.map((t) => t.currency));
  const cheapest = currencies.size === 1 ? Math.min(...trips.map((t) => t.price)) : null;
  const priceText = cheapest === null ? null : formatMoney(cheapest, first.currency, lang);
  const next = `${formatDate(first.departure_at, lang, { timeZone: first.timezone })} ${formatTime(first.departure_at, lang, { timeZone: first.timezone })}`;
  const n = companies.length;
  const ar = lang === 'ar';
  const answer = ar
    ? `يمكنك حجز رحلات باص من ${origin} إلى ${destination} أونلاين على مسار. ${n === 1 ? `الرحلات متاحة حاليًا من شركة ${companies[0]}` : `الرحلات متاحة حاليًا من ${n} شركات نقل مستقلة`}${priceText ? `، وتبدأ الأسعار من ${priceText}` : ''}. أقرب رحلة متاحة ${next}. قارن بين المواعيد والأسعار واختر الشركة المناسبة لك.`
    : `You can book bus trips from ${origin} to ${destination} online on MASAR. Trips are currently offered by ${n === 1 ? companies[0] : `${n} independent transport companies`}${priceText ? `, with prices starting from ${priceText}` : ''}. The next departure is ${next}. Compare times and prices and choose the company that suits you.`;
  const faq = ar
    ? [
        { q: `كام سعر رحلة ${origin} إلى ${destination}؟`, a: priceText ? `الأسعار المعروضة حاليًا تبدأ من ${priceText}. السعر النهائي بتحدده شركة النقل لكل رحلة.` : 'السعر بتحدده شركة النقل لكل رحلة وبيظهر في الجدول.' },
        { q: 'مين بيشغّل الرحلات؟', a: 'كل رحلة بتشغّلها شركة النقل المكتوبة جنبها. مسار منصة الحجز، مش مشغّل الباصات.' },
        { q: 'أحجز مكاني إزاي؟', a: 'اختار الشركة من الجدول وادخل على موقعها، وهناك تقدر تشوف الرحلة وتحجز مكانك.' },
      ]
    : [
        { q: `How much is a bus from ${origin} to ${destination}?`, a: priceText ? `Prices currently listed start from ${priceText}. The final price is set by the transport company for each trip.` : 'The price is set by the transport company for each trip and shown in the table.' },
        { q: 'Who runs the trips?', a: 'Each trip is operated by the company listed next to it. MASAR is the booking platform, not the bus operator.' },
        { q: 'How do I book a seat?', a: "Choose a company from the table and open its site, where you can see the trip and book your seat." },
      ];
  return {
    lang, origin, destination,
    title: ar ? `حجز باص ${origin} إلى ${destination} | مسار` : `Bus from ${origin} to ${destination} | MASAR`,
    description: ar ? `احجز باص من ${origin} إلى ${destination} أونلاين. قارن مواعيد وأسعار شركات النقل المتاحة واحجز مكانك على مسار.` : `Book a bus from ${origin} to ${destination} online. Compare departure times and prices from available transport companies and reserve your seat on MASAR.`,
    h1: ar ? `باص من ${origin} إلى ${destination}` : `Bus from ${origin} to ${destination}`,
    answer,
    tableTitle: ar ? 'الرحلات القادمة' : 'Upcoming trips',
    headers: ar ? ['الشركة', 'الموعد', 'السعر'] : ['Company', 'Departure', 'Price'],
    rows: trips.map((t) => ({
      company: t.company_name, companySlug: t.company_slug,
      when: `${formatDate(t.departure_at, lang, { timeZone: t.timezone })} ${formatTime(t.departure_at, lang, { timeZone: t.timezone })}`,
      price: formatMoney(t.price, t.currency, lang),
    })),
    faqTitle: ar ? 'أسئلة شائعة' : 'Common questions',
    faq,
  };
}
