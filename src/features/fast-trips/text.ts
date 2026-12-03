import type { FastTripBus } from './schema';

export type FastTripsLocale = 'ar' | 'en';

export const FAST_TRIPS_TEXT = {
  en: { title: 'Fast trips', subtitle: 'Pack & go, no fixed time', running: 'Running', from: 'From', noFare: 'Fare on request', noBus: 'No bus is running right now', cta: 'Request a seat', to: 'to' },
  ar: { title: 'رحلات سريعة', subtitle: 'احزم وانطلق بدون موعد ثابت', running: 'يعمل الآن', from: 'ابتداءً من', noFare: 'السعر عند الطلب', noBus: 'لا توجد حافلة تعمل الآن', cta: 'اطلب مقعدًا', to: 'إلى' },
} as const;

/** Where a bus is, by station names only. A missing station name (never expected) reads as nothing rather than "null". */
export function busWhere(b: FastTripBus, locale: FastTripsLocale): string {
  const ar = locale === 'ar';
  const at = b.station ?? '';
  switch (b.state) {
    case 'ready': return ar ? `بانتظار الانطلاق في ${at}` : `Waiting at ${at}`;
    case 'loading': return ar ? `تحميل الركاب في ${at}` : `Loading at ${at}`;
    case 'arrived': return ar ? `وصلت إلى ${at}` : `Arrived at ${at}`;
    case 'in_transit': return b.next_station ? (ar ? `بين ${at} و${b.next_station}` : `Between ${at} and ${b.next_station}`) : (ar ? `في الطريق من ${at}` : `On the way from ${at}`);
  }
}

export function formatFare(price: number | string, currency: string, locale: FastTripsLocale): string {
  try { return new Intl.NumberFormat(locale === 'ar' ? 'ar-EG' : 'en-GB', { style: 'currency', currency }).format(Number(price)); } catch { return `${price} ${currency}`; }
}
