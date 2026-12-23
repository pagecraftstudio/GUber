import type { HomeLocale } from '@/lib/seo/home-content';

/** /agents copy for travel offices and ticket sellers. Claims only what an agent gets today. Arabic is Egyptian colloquial: needs native review. */
export interface AgentsCopy { title: string; description: string; h1: string; intro: string; featuresTitle: string; features: string[]; stepsTitle: string; steps: string[]; contactTitle: string; contactText: string; contactCta: string; waMessage: string }

export const AGENTS_COPY: Record<HomeLocale, AgentsCopy> = {
  en: {
    title: 'Sell university bus trips with MASAR: a sales portal for agents and ticket offices in Egypt',
    description: 'MASAR gives travel offices and ticket sellers in Egypt a portal to sell seats on partner bus companies\' trips, collect cash or use a prepaid wallet, and see commission and settlements.',
    h1: 'MASAR for sales agents',
    intro: 'If you run an office or a team that sells bus tickets, MASAR lets you sell seats on the trips of bus companies you have an agreement with. You book for your customers, the company confirms, and every sale, commission and settlement is recorded.',
    featuresTitle: 'What an agent gets',
    features: [
      'A sales portal for your office: search the trips the companies you work with have opened to you and book seats for your customers.',
      'Cash collected at your branch, or a prepaid wallet you top up with the company.',
      'QR tickets for every confirmed sale, ready to show or print.',
      'Branches and team accounts with roles: owner, manager, accountant and sales agent.',
      'A clear agreement with each company: its commission, the routes you may sell and how often you settle.',
      'Refund requests that go to the company, with the refund policy shown to you up front.',
      'Sales, refunds, commission and settlement reports, in Arabic or English.',
      'Separate data: you see your own sales, and a company sees only what you sold on its trips.',
    ],
    stepsTitle: 'How to start',
    steps: ['Message us on WhatsApp and tell us about your office and the companies you work with.', 'We create your agent account and propose an agreement to each company.', 'When a company accepts, you add your branches and team and start selling.'],
    contactTitle: 'Talk to us',
    contactText: 'Message us on WhatsApp with your office and we will reply.',
    contactCta: 'Message us on WhatsApp',
    waMessage: 'Hello MASAR, I run a sales office and want to sell bus trips on MASAR.',
  },
  ar: {
    title: 'بيع رحلات باصات الجامعات مع مسار: بوابة مبيعات للوكلاء ومكاتب التذاكر في مصر',
    description: 'مسار بيدّي مكاتب السفر وبائعي التذاكر في مصر بوابة يبيعوا بيها كراسي في رحلات شركات الباصات المتعاقدين معاها، ويحصّلوا كاش أو يستخدموا محفظة مدفوعة مقدّم، ويشوفوا العمولة والتسويات.',
    h1: 'مسار لوكلاء المبيعات',
    intro: 'لو عندك مكتب أو فريق بيبيع تذاكر باصات، مسار بيخليك تبيع كراسي في رحلات شركات الباصات اللي عندك اتفاق معاها. إنت بتحجز لعملائك، والشركة بتأكد، وكل بيعة وعمولة وتسوية بتتسجّل.',
    featuresTitle: 'الوكيل بياخد إيه',
    features: [
      'بوابة مبيعات لمكتبك: دوّر على الرحلات اللي الشركات المتعاقد معاها فتحتها ليك واحجز كراسي لعملائك.',
      'كاش بيتحصّل في فرعك، أو محفظة مدفوعة مقدّم بتشحنها مع الشركة.',
      'تذاكر بكود QR لكل بيعة متأكدة، جاهزة للعرض أو الطباعة.',
      'فروع وحسابات للفريق بصلاحيات: مالك ومدير ومحاسب ومندوب مبيعات.',
      'اتفاق واضح مع كل شركة: عمولتها والخطوط اللي تقدر تبيعها وكل قد إيه بتسوّوا.',
      'طلبات استرداد بتروح للشركة، وسياسة الاسترداد قدامك من الأول.',
      'تقارير للمبيعات والمستردات والعمولة والتسويات، بالعربي أو الإنجليزي.',
      'بيانات منفصلة: إنت بتشوف مبيعاتك إنت، والشركة مش بتشوف غير اللي بعته على رحلاتها.',
    ],
    stepsTitle: 'نبدأ إزاي',
    steps: ['ابعتلنا على واتساب وعرّفنا بمكتبك والشركات اللي بتشتغل معاها.', 'بنفتح حساب الوكيل ونقترح اتفاق على كل شركة.', 'لما الشركة توافق، إنت بتضيف فروعك وفريقك وتبدأ تبيع.'],
    contactTitle: 'كلمنا',
    contactText: 'ابعتلنا على واتساب عن مكتبك وهنرد عليك.',
    contactCta: 'كلمنا على واتساب',
    waMessage: 'أهلاً مسار، عندي مكتب مبيعات وعايز أبيع رحلات باصات على مسار.',
  },
};
