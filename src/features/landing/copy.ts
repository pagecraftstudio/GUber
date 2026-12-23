import { HOME_COPY, type HomeLocale } from '@/lib/seo/home-content';

/** Landing-only strings (hero, buttons, business band). Text shared with search engines (intro, steps, FAQ) stays in HOME_COPY. Arabic is Egyptian colloquial: needs native review. */
export interface LandingCopy {
  login: string; account: string; themeLabel: string; themeDark: string; themeLight: string; book: string; bookHint: string; companies: string; langLabel: string; bookHref: string;
  businessTitle: string; businessText: string; contact: string; agentsText: string; agents: string;
  credit: string;
}

export const LANDING: Record<HomeLocale, LandingCopy> = {
  ar: {
    login: 'دخول', account: 'حسابي', themeLabel: 'تبديل الوضع الليلي', themeDark: 'ليلي', themeLight: 'نهاري', book: 'احجز رحلتك', bookHint: 'دوّر على الرحلات وقارن بين الشركات', companies: 'شركة نقل؟ تواصل معنا', langLabel: 'English', bookHref: '/book',
    businessTitle: 'عندك شركة نقل؟', businessText: 'شركات النقل بتاخد موقع خاص بيها على مسار تدير منه خطوطها ورحلاتها وحجوزاتها.', contact: 'تواصل معنا',
    agentsText: 'مكتب سفر أو بتبيع تذاكر؟ ابيع رحلات الشركات دي من بوابة مسار للوكلاء.', agents: 'مسار للوكلاء',
    credit: 'بدعم من MALAKY Studio',
  },
  en: {
    login: 'Sign in', account: 'My account', themeLabel: 'Switch light or dark mode', themeDark: 'Dark', themeLight: 'Light', book: 'Book your trip', bookHint: 'Search trips and compare companies', companies: 'Transport company? Contact us', langLabel: 'العربية', bookHref: '/en/book',
    businessTitle: 'Run a transport company?', businessText: 'Transport companies get their own website on MASAR where they manage routes, trips and bookings.', contact: 'Contact us',
    agentsText: 'Run a travel office or sell tickets? Sell these companies\' trips from the MASAR agent portal.', agents: 'MASAR for agents',
    credit: 'Powered by MALAKY Studio',
  },
};

export const copyFor = (l: HomeLocale) => ({ ...HOME_COPY[l], ...LANDING[l] });
