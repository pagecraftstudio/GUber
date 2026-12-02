import type { PaymentMethod, PaymentOutcome } from './types';

/** Cash screens (driver + office). ARABIC IS A DRAFT for the named reviewer (O1/D10), same status as the rest of the shuttle screens. */
type Lang = 'en' | 'ar';
type Strings = {
  // driver card
  cashTitle: string; cashNone: string; dueNow: string; onBoard: string; collect: string; amountLabel: string; methodLabel: string; balance: (n: string) => string;
  noRideTitle: string; noRideBody: string;
  // office page
  pageTitle: string; service: string; date: string; day: string; noDay: string; due: string; collected: string; outstanding: string; passBookings: string;
  byCollector: string; byCollectorHint: string; noCollector: string; unpaidTitle: string; unpaidNone: string; passenger: string; trip: string; run: string;
  override: string; overrideHint: string; ledger: string; ledgerNone: string; voidBtn: string; voidReason: string; voidConfirm: string; voided: string; kindCollect: string; kindVoid: string;
  anonymous: string; seats: string; time: string; amount: string; method: string; booking: string;
  method_: Record<PaymentMethod, string>; outcome: Record<PaymentOutcome, string>; collectedOk: (amount: string) => string; voidedOk: (amount: string) => string;
  errors: Record<string, string>;
};

const EN: Strings = {
  cashTitle: 'Fares to collect', cashNone: 'Nothing to collect.', dueNow: 'Got off, pay now', onBoard: 'On the bus', collect: 'Collect', amountLabel: 'Amount', methodLabel: 'Method', balance: (n) => `Balance ${n}`,
  noRideTitle: 'No ride left on the pass?', noRideBody: 'Add the student as a walk-in above, then collect the fare here once they get off.',
  pageTitle: 'Shuttle cash', service: 'Service', date: 'Date', day: 'Day', noDay: 'No operating day on this date.', due: 'Due', collected: 'Collected', outstanding: 'Outstanding', passBookings: 'Pass rides (not charged)',
  byCollector: 'Collected per person', byCollectorHint: 'Compare with the cash each person hands in.', noCollector: 'Nobody collected yet.', unpaidTitle: 'Unpaid rides', unpaidNone: 'Every finished ride is paid.',
  passenger: 'Passenger', trip: 'Trip', run: 'Run', override: 'Allow more than the balance', overrideHint: 'Manager only. Logged.', ledger: 'Latest payments', ledgerNone: 'No payments yet.',
  voidBtn: 'Void', voidReason: 'Reason', voidConfirm: 'Void this payment', voided: 'Voided', kindCollect: 'Collected', kindVoid: 'Void entry', anonymous: 'Walk-in', seats: 'seats', time: 'Time', amount: 'Amount', method: 'Method', booking: 'Booking',
  method_: { cash: 'Cash', vodafone_cash: 'Vodafone Cash', instapay: 'InstaPay' },
  outcome: {
    collected: 'Collected.', already_paid: 'This ride is already fully paid.', over_collection: 'That is more than the balance.', pass_booking: 'This is a pass ride. It is never charged.',
    not_boarded: 'The passenger has not boarded yet.', method_unavailable: 'The company does not accept this method.', voided: 'Payment voided.', already_voided: 'This payment was already voided.', not_reconciled: 'This day is not reconciled. Use Collect.', no_open_day: 'Open the next day of this service first. The cash is counted there.', unknown: 'Not accepted. Try again.',
  },
  collectedOk: (a) => `${a} collected.`, voidedOk: (a) => `${a} voided.`,
  errors: {
    shuttle_key_reused: 'That press was already used for another action. Try again.', forbidden: 'You cannot do that.', not_found: 'Not found. The screen is refreshed.', validation: 'Check the details and try again.',
    rate_limited: 'Too many attempts. Wait a minute.', unauthenticated: 'Sign in again to continue.', shuttle_not_in_plan: 'The shuttle is not available right now.',
  },
};

const AR: Strings = {
  cashTitle: 'أجرة مطلوب تحصيلها', cashNone: 'لا شيء للتحصيل.', dueNow: 'نزل، يدفع الآن', onBoard: 'على الحافلة', collect: 'حصّل', amountLabel: 'المبلغ', methodLabel: 'الطريقة', balance: (n) => `المتبقي ${n}`,
  noRideTitle: 'انتهت رحلات الباقة؟', noRideBody: 'أضف الطالب كراكب بدون حجز بالأعلى، ثم حصّل الأجرة هنا عند نزوله.',
  pageTitle: 'نقدية الشاتل', service: 'الخدمة', date: 'التاريخ', day: 'اليوم', noDay: 'لا يوجد يوم تشغيل في هذا التاريخ.', due: 'المستحق', collected: 'المحصّل', outstanding: 'المتبقي', passBookings: 'رحلات الباقات (بدون أجرة)',
  byCollector: 'المحصّل لكل شخص', byCollectorHint: 'قارنه بالنقدية التي يسلّمها كل شخص.', noCollector: 'لم يحصّل أحد بعد.', unpaidTitle: 'رحلات غير مدفوعة', unpaidNone: 'كل الرحلات المنتهية مدفوعة.',
  passenger: 'الراكب', trip: 'الرحلة', run: 'الدورة', override: 'السماح بأكثر من المتبقي', overrideHint: 'للمدير فقط. يُسجَّل.', ledger: 'آخر المدفوعات', ledgerNone: 'لا توجد مدفوعات بعد.',
  voidBtn: 'إلغاء', voidReason: 'السبب', voidConfirm: 'إلغاء هذه الدفعة', voided: 'مُلغاة', kindCollect: 'تحصيل', kindVoid: 'قيد إلغاء', anonymous: 'بدون حجز', seats: 'مقاعد', time: 'الوقت', amount: 'المبلغ', method: 'الطريقة', booking: 'الحجز',
  method_: { cash: 'نقدًا', vodafone_cash: 'فودافون كاش', instapay: 'إنستا باي' },
  outcome: {
    collected: 'تم التحصيل.', already_paid: 'هذه الرحلة مدفوعة بالكامل.', over_collection: 'المبلغ أكبر من المتبقي.', pass_booking: 'هذه رحلة باقة. لا تُحصَّل عليها أجرة.',
    not_boarded: 'الراكب لم يصعد بعد.', method_unavailable: 'الشركة لا تقبل هذه الطريقة.', voided: 'أُلغيت الدفعة.', already_voided: 'أُلغيت هذه الدفعة من قبل.', not_reconciled: 'هذا اليوم لم تتم تسويته. استخدم «حصّل».', no_open_day: 'افتح اليوم التالي لهذه الخدمة أولًا. تُحتسب النقدية فيه.', unknown: 'لم يُقبل. حاول مرة أخرى.',
  },
  collectedOk: (a) => `تم تحصيل ${a}.`, voidedOk: (a) => `أُلغي ${a}.`,
  errors: {
    shuttle_key_reused: 'استُخدمت هذه الضغطة لإجراء آخر. حاول مرة أخرى.', forbidden: 'لا يمكنك تنفيذ ذلك.', not_found: 'غير موجود. تم تحديث الشاشة.', validation: 'راجع البيانات وحاول مرة أخرى.',
    rate_limited: 'محاولات كثيرة. انتظر دقيقة.', unauthenticated: 'سجّل الدخول مرة أخرى للمتابعة.', shuttle_not_in_plan: 'خدمة الشاتل غير متاحة الآن.',
  },
};

export const CASH: Record<Lang, Strings> = { en: EN, ar: AR };
export const cashError = (lang: Lang, code: string, detail?: string): string => {
  const m = CASH[lang].errors;
  return m[detail ?? ''] ?? m[code] ?? (lang === 'ar' ? 'حدث خطأ. حاول مرة أخرى.' : 'Something went wrong. Try again.');
};
