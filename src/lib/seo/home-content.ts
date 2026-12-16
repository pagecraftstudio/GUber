/**
 * Server-rendered copy under the marketplace home (the app above it is client-only, so crawlers and AI engines
 * otherwise see no text). Claims only what the product does today. Arabic is Egyptian colloquial: needs native review.
 */
export type HomeLocale = 'ar' | 'en';
export interface HomeCopy {
  h1: string;
  intro: string;
  stepsTitle: string;
  steps: string[];
  faqTitle: string;
  faq: { q: string; a: string }[];
}

export const HOME_COPY: Record<HomeLocale, HomeCopy> = {
  en: {
    h1: 'MASAR: university bus booking in Egypt',
    intro:
      'MASAR (MasarBus Egypt) is a booking platform where students and parents find university bus trips from independent transport companies in Egypt, compare them and book a seat online.',
    stepsTitle: 'How it works',
    steps: [
      'Search trips by where you leave from and where you are going.',
      'Pick a trip from the company that suits you and book your seat.',
      'Keep your booking and ticket in your account.',
    ],
    faqTitle: 'Common questions',
    faq: [
      { q: 'What is MASAR?', a: 'MASAR is an online platform for booking university bus trips in Egypt. The buses are run by independent transport companies that list their trips on MASAR.' },
      { q: 'Who runs the buses?', a: 'Each trip is operated by the transport company that lists it. MASAR is the booking platform, not the bus operator.' },
      { q: 'How do I book a seat?', a: 'Search for your trip, choose the one you want, and book it. You need an account to book, and your bookings and tickets stay in it.' },
      { q: 'What can I see before I book?', a: 'Each trip shows its date and time, the company and its rating, the stops with their times, the bus, the driver\'s first name, the seats left and the price.' },
      { q: 'How does boarding work?', a: 'After you book, your ticket in your account has a QR code. The driver scans it when you board.' },
      { q: 'Can I subscribe instead of booking trip by trip?', a: 'Some transport companies offer subscription plans for regular riders. You manage your subscriptions in your account.' },
      { q: 'Can I see how riders rate a company?', a: 'Yes. A company\'s average rating is shown on its trips once it has enough ratings from riders.' },
      { q: 'Can a transport company use MASAR?', a: 'Yes. Transport companies get their own website on MASAR where they manage routes, trips and bookings.' },
    ],
  },
  ar: {
    h1: 'مسار: حجز باصات الجامعات في مصر',
    intro:
      'مسار (مسار باص مصر) منصة بتخليك تدوّر على رحلات باصات الجامعات من شركات نقل مستقلة في مصر، وتقارن بينهم وتحجز مكانك أونلاين.',
    stepsTitle: 'بتشتغل إزاي',
    steps: [
      'دوّر على الرحلة من مكان ما بتتحرك لحد وجهتك.',
      'اختار الرحلة المناسبة من الشركة اللي تعجبك واحجز مكانك.',
      'حجزك وتذكرتك بيفضلوا في حسابك.',
    ],
    faqTitle: 'أسئلة شائعة',
    faq: [
      { q: 'يعني إيه مسار؟', a: 'مسار منصة أونلاين لحجز رحلات باصات الجامعات في مصر. الباصات بتشغلها شركات نقل مستقلة بتعرض رحلاتها على مسار.' },
      { q: 'مين بيشغّل الباصات؟', a: 'كل رحلة بتشغّلها شركة النقل اللي عرضتها. مسار منصة الحجز، مش مشغّل الباصات.' },
      { q: 'أحجز مكاني إزاي؟', a: 'دوّر على رحلتك، اختار اللي عايزها واحجزها. لازم يكون عندك حساب عشان تحجز، وحجوزاتك وتذاكرك بتفضل فيه.' },
      { q: 'إيه اللي بشوفه قبل ما أحجز؟', a: 'كل رحلة بتعرض تاريخها وميعادها، والشركة وتقييمها، ونقاط التوقف بمواعيدها، والباص، والاسم الأول للسواق، والمقاعد المتاحة والسعر.' },
      { q: 'الركوب بيتم إزاي؟', a: 'بعد ما تحجز، تذكرتك في حسابك فيها كود QR. السواق بيمسحه وقت ما تركب.' },
      { q: 'ينفع أشترك بدل ما أحجز كل رحلة لوحدها؟', a: 'بعض شركات النقل بتقدّم اشتراكات للركاب الدايمين. وبتتابع اشتراكاتك من حسابك.' },
      { q: 'أقدر أشوف تقييم الركاب للشركة؟', a: 'أيوه. متوسط تقييم الشركة بيظهر على رحلاتها لما يبقى عندها تقييمات كفاية من الركاب.' },
      { q: 'ينفع شركة نقل تستخدم مسار؟', a: 'أيوه. شركات النقل بتاخد موقع خاص بيها على مسار تدير منه خطوطها ورحلاتها وحجوزاتها.' },
    ],
  },
};

/** FAQPage built from the exact text shown on the page (Google requires the markup to match visible content). */
export function homeFaqJsonLd(only?: HomeLocale): object {
  return {
    '@context': 'https://schema.org',
    '@type': 'FAQPage',
    mainEntity: (only ? [only] : (['ar', 'en'] as const)).flatMap((l) =>
      HOME_COPY[l].faq.map((f) => ({
        '@type': 'Question', name: f.q, inLanguage: l,
        acceptedAnswer: { '@type': 'Answer', text: f.a },
      })),
    ),
  };
}
