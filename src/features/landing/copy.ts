import { HOME_COPY, type HomeLocale } from '@/lib/seo/home-content';

/** Landing-only strings (hero, buttons, business band). Text shared with search engines (intro, steps, FAQ) stays in HOME_COPY. Arabic is Egyptian colloquial: needs native review. */
export interface LandingCopy {
  login: string; account: string; themeLabel: string; themeDark: string; themeLight: string; book: string; bookHint: string; companies: string; langLabel: string; bookHref: string;
  tripLabel: string; stops: [string, string, string]; tripFoot: string;
  businessTitle: string; businessText: string; contact: string;
  credit: string;
}

export const LANDING: Record<HomeLocale, LandingCopy> = {
  ar: {
    login: 'دخول', account: 'حسابي', themeLabel: 'تبديل الوضع الليلي', themeDark: 'ليلي', themeLight: 'نهاري', book: 'احجز رحلتك', bookHint: 'دوّر على الرحلات وقارن بين الشركات', companies: 'شركة نقل؟ تواصل معنا', langLabel: 'English', bookHref: '/book',
    tripLabel: 'رحلتك', stops: ['مكانك', 'محطة الركوب', 'الجامعة'], tripFoot: 'اختار الشركة واحجز مكانك',
    businessTitle: 'عندك شركة نقل؟', businessText: 'شركات النقل بتاخد موقع خاص بيها على مسار تدير منه خطوطها ورحلاتها وحجوزاتها.', contact: 'تواصل معنا',
    credit: 'بدعم من MALAKY Studio',
  },
  en: {
    login: 'Sign in', account: 'My account', themeLabel: 'Switch light or dark mode', themeDark: 'Dark', themeLight: 'Light', book: 'Book your trip', bookHint: 'Search trips and compare companies', companies: 'Transport company? Contact us', langLabel: 'العربية', bookHref: '/en/book',
    tripLabel: 'Your trip', stops: ['Your place', 'Pickup stop', 'University'], tripFoot: 'Pick a company and book your seat',
    businessTitle: 'Run a transport company?', businessText: 'Transport companies get their own website on MASAR where they manage routes, trips and bookings.', contact: 'Contact us',
    credit: 'Powered by MALAKY Studio',
  },
};

export const copyFor = (l: HomeLocale) => ({ ...HOME_COPY[l], ...LANDING[l] });
