import { an } from './arNum';
import type { Lang } from '@/features/dashboard/messages';
import type { ManifestPhase } from './manifestGroups';

/** Manifest screen text. ARABIC IS A DRAFT for the named reviewer. */
export type ManifestText = {
  title: string; subtitle: string; back: string; noService: string; noDay: string; noRuns: string; runTitle: (n: number, plate: string) => string;
  driver: string; now: string; onboard: (n: number) => string; waiting: (n: number) => string; empty: string; finishedRuns: string;
  phase: Record<ManifestPhase, string>; at: (phase: ManifestPhase, station: string) => string;
  passenger: string; trip: string; seats: string; ticket: string; payment: string; anonymous: string; walkInTag: string;
  ticketOk: (n: number) => string; ticketNone: string; unpaid: (amount: string) => string; settled: string;
  updated: string; autoRefresh: string; refreshNow: string; offline: string;
};

export const MT: Record<Lang, ManifestText> = {
  en: {
    title: 'Manifest', subtitle: 'Who is waiting, on board and dropped off, by station.', back: 'Back to the shuttle', noService: 'No shuttle service is live.', noDay: 'No operating day today.', noRuns: 'No passengers on the manifest yet.',
    runTitle: (n, plate) => `Run ${n} · ${plate}`, driver: 'Driver', now: 'Now at', onboard: (n) => `${n} on board`, waiting: (n) => `${n} waiting to board`, empty: 'Nobody here.', finishedRuns: 'Finished runs',
    phase: { waiting: 'Waiting', alighting: 'Getting off now', onboard: 'On board', alighted: 'Dropped off' },
    at: (p, s) => (p === 'waiting' ? `Boarding at ${s}` : p === 'alighted' ? `Dropped at ${s}` : `Getting off at ${s}`),
    passenger: 'Passenger', trip: 'Trip', seats: 'Seats', ticket: 'Ticket', payment: 'Payment', anonymous: 'Walk-in', walkInTag: 'Walk-in',
    ticketOk: (n) => `${n} valid`, ticketNone: 'No ticket', unpaid: (a) => `Unpaid ${a}`, settled: 'Settled', updated: 'Updated', autoRefresh: 'refreshes every 10 seconds.', refreshNow: 'Refresh now', offline: 'You are offline. This list may be out of date.',
  },
  ar: {
    title: 'كشف الركاب', subtitle: 'من ينتظر ومن على الحافلة ومن نزل، حسب المحطة.', back: 'العودة إلى الشاتل', noService: 'لا توجد خدمة شاتل مفعّلة.', noDay: 'لا يوجد يوم تشغيل اليوم.', noRuns: 'لا يوجد ركاب في الكشف بعد.',
    runTitle: (n, plate) => `الرحلة ${an(n)} · ${plate}`, driver: 'السائق', now: 'الآن عند', onboard: (n) => `${n} على الحافلة`, waiting: (n) => `${n} بانتظار الصعود`, empty: 'لا أحد هنا.', finishedRuns: 'رحلات منتهية',
    phase: { waiting: 'ينتظر', alighting: 'ينزل الآن', onboard: 'على الحافلة', alighted: 'نزل' },
    at: (p, s) => (p === 'waiting' ? `يصعد من ${s}` : p === 'alighted' ? `نزل في ${s}` : `ينزل في ${s}`),
    passenger: 'الراكب', trip: 'الرحلة', seats: 'المقاعد', ticket: 'التذكرة', payment: 'الدفع', anonymous: 'بدون حجز مسبق', walkInTag: 'بدون حجز مسبق',
    ticketOk: (n) => `${n} صالحة`, ticketNone: 'بلا تذكرة', unpaid: (a) => `غير مدفوع ${a}`, settled: 'مسدَّد', updated: 'آخر تحديث', autoRefresh: 'يتحدث كل 10 ثوانٍ.', refreshNow: 'حدّث الآن', offline: 'أنت غير متصل. قد تكون القائمة قديمة.',
  },
};
