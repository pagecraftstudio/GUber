import type { Method } from './types';

/** Close / reconcile screen. ARABIC IS A DRAFT for the named reviewer, same status as the rest of the shuttle screens. */
type Lang = 'en' | 'ar';
type Strings = {
  title: string; service: string; noDay: string; status: Record<string, string>; closeTitle: string; closeHint: string; closeBtn: string;
  blockers: { sessionsLive: (n: number) => string; legsInTransit: (n: number) => string; aboard: (n: number) => string };
  attentionTitle: string; attentionNone: string; attention: { halted: (n: number) => string; overdueLegs: (n: number) => string; requestsWaiting: (n: number) => string };
  cashTitle: string; cashHint: string; expected: string; declared: string; difference: string; note: string; noteHint: string; reconcileBtn: string; noLines: string; anonymous: string;
  due: string; collected: string; outstanding: string; passBookings: string; unpaidBookings: string; doneTitle: string; by: string; noCash: string; notYetClosed: string;
  method_: Record<Method, string>; closeOutcome: Record<string, string>; reconcileOutcome: Record<string, string>; errors: Record<string, string>;
};

const EN: Strings = {
  title: 'Close the day', service: 'Service', noDay: 'No operating day on this date.', status: { open: 'Open', closed: 'Closed', reconciled: 'Cash reconciled', cancelled: 'Cancelled' },
  closeTitle: 'Close the day', closeHint: 'Closing sweeps what is left and stops new bookings. It cannot be undone.', closeBtn: 'Close the day',
  blockers: { sessionsLive: (n) => `${n} bus session(s) not finished`, legsInTransit: (n) => `${n} leg(s) still moving`, aboard: (n) => `${n} passenger(s) still aboard` },
  attentionTitle: 'Needs attention', attentionNone: 'Nothing needs attention.', attention: { halted: (n) => `${n} bus(es) halted`, overdueLegs: (n) => `${n} leg(s) overdue`, requestsWaiting: (n) => `${n} request(s) waiting for a decision` },
  cashTitle: 'Reconcile cash', cashHint: 'Enter the money each person handed in. A difference needs a note.', expected: 'Expected', declared: 'Handed in', difference: 'Difference',
  note: 'Note', noteHint: 'Required when an amount differs.', reconcileBtn: 'Reconcile cash', noLines: 'No money was collected on this day.', anonymous: 'Unknown collector',
  due: 'Due', collected: 'Collected', outstanding: 'Still unpaid', passBookings: 'Pass rides', unpaidBookings: 'Unpaid rides', doneTitle: 'Reconciled', by: 'by', noCash: 'You do not have access to the cash figures.', notYetClosed: 'Close the day first.',
  method_: { cash: 'Cash', vodafone_cash: 'Vodafone Cash', instapay: 'InstaPay' },
  closeOutcome: { closed: 'Day closed.', already_closed: 'The day was already closed.', blocked: 'The day cannot be closed yet.', not_open: 'This day is not open.', unknown: 'Not accepted. Refresh and try again.' },
  reconcileOutcome: { reconciled: 'Cash reconciled.', already_reconciled: 'This day was already reconciled.', not_closed: 'Close the day first.', declaration_mismatch: 'The figures changed. The screen is refreshed; enter them again.', note_required: 'Add a note: an amount differs from what was expected.', unknown: 'Not accepted. Refresh and try again.' },
  errors: { forbidden: 'You cannot do that.', not_found: 'Not found. The screen is refreshed.', validation: 'Check the amounts and the note (3 to 300 characters).', rate_limited: 'Too many attempts. Wait a minute.', unauthenticated: 'Sign in again to continue.', shuttle_not_in_plan: 'The shuttle is not available right now.' },
};

const AR: Strings = {
  title: 'إغلاق اليوم', service: 'الخدمة', noDay: 'لا يوجد يوم تشغيل في هذا التاريخ.', status: { open: 'مفتوح', closed: 'مغلق', reconciled: 'تمت تسوية النقدية', cancelled: 'ملغي' },
  closeTitle: 'إغلاق اليوم', closeHint: 'الإغلاق ينهي ما تبقى ويوقف الحجوزات الجديدة. لا يمكن التراجع عنه.', closeBtn: 'أغلق اليوم',
  blockers: { sessionsLive: (n) => `${n} جلسة حافلة لم تنتهِ`, legsInTransit: (n) => `${n} مرحلة ما زالت جارية`, aboard: (n) => `${n} راكب ما زال على الحافلة` },
  attentionTitle: 'يحتاج انتباهك', attentionNone: 'لا شيء يحتاج انتباهك.', attention: { halted: (n) => `${n} حافلة متوقفة`, overdueLegs: (n) => `${n} مرحلة متأخرة`, requestsWaiting: (n) => `${n} طلب بانتظار القرار` },
  cashTitle: 'تسوية النقدية', cashHint: 'أدخل المبلغ الذي سلّمه كل شخص. أي فرق يحتاج ملاحظة.', expected: 'المتوقع', declared: 'المُسلَّم', difference: 'الفرق',
  note: 'ملاحظة', noteHint: 'مطلوبة عند وجود فرق.', reconcileBtn: 'سوِّ النقدية', noLines: 'لم تُحصَّل أي نقدية في هذا اليوم.', anonymous: 'محصّل غير معروف',
  due: 'المستحق', collected: 'المحصّل', outstanding: 'غير مدفوع بعد', passBookings: 'رحلات الباقة', unpaidBookings: 'رحلات غير مدفوعة', doneTitle: 'تمت التسوية', by: 'بواسطة', noCash: 'ليس لديك صلاحية عرض أرقام النقدية.', notYetClosed: 'أغلق اليوم أولًا.',
  method_: { cash: 'نقدًا', vodafone_cash: 'فودافون كاش', instapay: 'إنستا باي' },
  closeOutcome: { closed: 'تم إغلاق اليوم.', already_closed: 'اليوم مغلق بالفعل.', blocked: 'لا يمكن إغلاق اليوم بعد.', not_open: 'هذا اليوم غير مفتوح.', unknown: 'لم يُقبل. حدّث الشاشة وحاول مرة أخرى.' },
  reconcileOutcome: { reconciled: 'تمت تسوية النقدية.', already_reconciled: 'تمت تسوية هذا اليوم من قبل.', not_closed: 'أغلق اليوم أولًا.', declaration_mismatch: 'تغيّرت الأرقام. تم تحديث الشاشة؛ أدخلها من جديد.', note_required: 'أضف ملاحظة: يوجد مبلغ يختلف عن المتوقع.', unknown: 'لم يُقبل. حدّث الشاشة وحاول مرة أخرى.' },
  errors: { forbidden: 'لا يمكنك تنفيذ ذلك.', not_found: 'غير موجود. تم تحديث الشاشة.', validation: 'راجع المبالغ والملاحظة (من 3 إلى 300 حرف).', rate_limited: 'محاولات كثيرة. انتظر دقيقة.', unauthenticated: 'سجّل الدخول مرة أخرى للمتابعة.', shuttle_not_in_plan: 'خدمة الشاتل غير متاحة الآن.' },
};

export const CLOSE: Record<Lang, Strings> = { en: EN, ar: AR };
export const closeError = (lang: Lang, code: string, detail?: string): string => {
  const m = CLOSE[lang].errors;
  return m[detail ?? ''] ?? m[code] ?? (lang === 'ar' ? 'حدث خطأ. حاول مرة أخرى.' : 'Something went wrong. Try again.');
};
