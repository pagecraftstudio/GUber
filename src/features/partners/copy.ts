import type { HomeLocale } from '@/lib/seo/home-content';

/** /partners copy for bus companies. Claims only what a company gets today. Arabic is Egyptian colloquial: needs native review. */
export interface PartnersCopy { title: string; description: string; h1: string; intro: string; featuresTitle: string; features: string[]; financeTitle: string; financeIntro: string; finance: string[]; stepsTitle: string; steps: string[]; contactTitle: string; contactText: string; contactCta: string; waMessage: string }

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
    financeTitle: 'Know what the company earns',
    financeIntro: 'An optional finance section keeps the money side next to the trips. Company staff with finance permission see it; it is switched on per company.',
    finance: [
      'Revenue from bookings, refunds and other income, counted when the cash is received.',
      'Expenses by category with receipt photos. A wrong entry is voided with a reason, never deleted.',
      'Profit per trip, bus and route, so you see which lines make money.',
      'Driver payroll by month: a fixed salary, a per-trip rate or both, approved and then paid.',
      'Month close that locks past expenses, with Excel export and a printable report.',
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
    financeTitle: 'اعرف الشركة بتكسب كام',
    financeIntro: 'قسم مالية اختياري بيخلّي الفلوس جنب الرحلات. بيشوفه الموظفين اللي معاهم صلاحية المالية، وبيتفعّل لكل شركة لوحدها.',
    finance: [
      'إيرادات من الحجوزات والمرتجعات ودخل تاني، بتتحسب وقت استلام الفلوس.',
      'مصروفات حسب النوع مع صور الإيصالات. أي إدخال غلط بيتلغي بسبب مكتوب ومش بيتمسح.',
      'الربح لكل رحلة وباص وخط، فتعرف أنهي خطوط بتكسّب.',
      'مرتبات السواقين شهرياً: مرتب ثابت أو سعر للرحلة أو الاتنين، بتتعتمد وبعدين تتدفع.',
      'قفل الشهر بيقفل المصروفات القديمة، مع تصدير إكسل وتقرير للطباعة.',
    ],
    stepsTitle: 'نبدأ إزاي',
    steps: ['ابعتلنا على واتساب وعرّفنا بشركتك وخطوطك.', 'بنجهّز حساب الشركة وعنوان الموقع.', 'إنت بتضيف الخطوط والباصات والسواقين والرحلات وبعدين تنشر موقعك.'],
    contactTitle: 'كلمنا',
    contactText: 'ابعتلنا على واتساب عن شركتك وهنرد عليك.',
    contactCta: 'كلمنا على واتساب',
    waMessage: 'أهلاً مسار، عندي شركة باصات وعايز أعرف أكتر.',
  },
};
