import type { HomeLocale } from '@/lib/seo/home-content';

/** /partners copy for bus companies. Claims only what a company gets today. Arabic is Egyptian colloquial: needs native review. */
export interface PartnersCopy { title: string; description: string; h1: string; intro: string; featuresTitle: string; features: string[]; stepsTitle: string; steps: string[]; contactTitle: string; contactText: string; contactCta: string; waMessage: string }

export const PARTNERS_COPY: Record<HomeLocale, PartnersCopy> = {
  en: {
    title: 'MASAR for bus companies: booking and fleet management software for university transport in Egypt',
    description: 'MASAR gives bus companies in Egypt their own booking website plus tools for routes, trips, buses, drivers, bookings and boarding. Each company keeps its own data and brand.',
    h1: 'MASAR for bus companies',
    intro: 'MASAR (مسار) is a booking and management platform for bus transport companies in Egypt. Each company gets its own website and its own back office. Customers find the company\'s trips on MASAR and book seats online.',
    featuresTitle: 'What a company gets',
    features: [
      'Its own public website with its logo, colors and address, where customers see trips and book.',
      'Routes with ordered stops, scheduled trips, buses and drivers in one dashboard.',
      'Online bookings and customer records, with seat limits enforced so a trip is never oversold.',
      'Tickets with a QR code that drivers scan when passengers board.',
      'Route subscriptions for regular riders, and a driver view with the day\'s trips.',
      'Staff accounts with roles, so each person sees only what their job needs.',
      'Separate data per company: one company can never see another company\'s bookings or customers.',
    ],
    stepsTitle: 'How to start',
    steps: ['Message us on WhatsApp and tell us about your company and routes.', 'We set up your company account and website address.', 'You add routes, buses, drivers and trips, then publish your site.'],
    contactTitle: 'Talk to us',
    contactText: 'Message us on WhatsApp with your company and we will reply.',
    contactCta: 'Message us on WhatsApp',
    waMessage: 'Hello MASAR, I run a bus company and want to know more.',
  },
  ar: {
    title: 'مسار لشركات النقل: برنامج حجز وإدارة رحلات باصات الجامعات في مصر',
    description: 'مسار بيدّي شركات الباصات في مصر موقع حجز خاص بيها وأدوات لإدارة الخطوط والرحلات والباصات والسواقين والحجوزات والركوب. كل شركة بياناتها وهويتها لوحدها.',
    h1: 'مسار لشركات النقل',
    intro: 'مسار منصة حجز وإدارة لشركات نقل الباصات في مصر. كل شركة بتاخد موقع خاص بيها ولوحة تحكم لوحدها، والعملاء بيلاقوا رحلاتها على مسار ويحجزوا مكانهم أونلاين.',
    featuresTitle: 'الشركة بتاخد إيه',
    features: [
      'موقع عام خاص بالشركة بلوجوها وألوانها وعنوانها، العملاء بيشوفوا فيه الرحلات ويحجزوا.',
      'خطوط بمحطات مترتبة ورحلات مجدولة وباصات وسواقين في لوحة تحكم واحدة.',
      'حجوزات أونلاين وسجل عملاء، وعدد الكراسي متحكم فيه فمفيش رحلة بتتحجز أكتر من سعتها.',
      'تذاكر بكود QR السواق بيعمل له مسح وقت ركوب الراكب.',
      'اشتراكات خطوط للركاب المنتظمين، وشاشة للسواق فيها رحلات اليوم.',
      'حسابات للموظفين بصلاحيات، فكل واحد بيشوف اللي شغله محتاجه بس.',
      'بيانات كل شركة منفصلة: أي شركة مستحيل تشوف حجوزات أو عملاء شركة تانية.',
    ],
    stepsTitle: 'نبدأ إزاي',
    steps: ['ابعتلنا على واتساب وعرّفنا بشركتك وخطوطك.', 'بنجهّز حساب الشركة وعنوان الموقع.', 'إنت بتضيف الخطوط والباصات والسواقين والرحلات وبعدين تنشر موقعك.'],
    contactTitle: 'كلمنا',
    contactText: 'ابعتلنا على واتساب عن شركتك وهنرد عليك.',
    contactCta: 'كلمنا على واتساب',
    waMessage: 'أهلاً مسار، عندي شركة باصات وعايز أعرف أكتر.',
  },
};
