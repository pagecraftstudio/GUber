import { an } from './arNum';
import type { Lang } from '@/features/dashboard/messages';
import type { ActionOutcome } from '@/features/dashboard/form-state';
import type { BookingStatus } from './types';

type Say = (o: ActionOutcome, time: (iso: string | null | undefined) => string) => string;
export type BoardText = {
  title: string; subtitle: string; back: string; requestsLink: string; service: string; noService: string; noDay: string; dayNotOpen: string; pending: (n: number) => string; nothingPending: string;
  runTitle: (n: number, plate: string) => string; driver: string; now: string; seats: string; accepting: string; notAccepting: Record<string, string>; hops: string; hopFree: string; hopTaken: string;
  requests: string; confirmed: string; closed: string; noneConfirmed: string; noneClosed: string; finishedRuns: string;
  passenger: string; trip: string; seatsCol: string; requestedAt: string; expiresAt: string; status: string; actions: string; ticketsCol: string; walkInTag: string; staffTag: string; phoneHidden: string;
  fits: (free: number) => string; noFit: (free: number) => string; passed: string; previewHint: string;
  confirm: string; reject: string; cancel: string; rejectReason: string; cancelReason: string; cancelHint: string; working: string;
  statusLabel: Record<BookingStatus, string>; decidedBy: (name: string, time: string) => string; cancelledBy: (name: string, time: string) => string;
  answerTitle: string; outcome: Record<string, Say>;
  updated: string; autoRefresh: string; refreshNow: string; offline: string;
  customerLink: string; customerLinkHint: string; walkIn: string; walkInOff: string; walkInHint: string; destination: string; walkInSeats: string; walkInAdd: string; walkInClosed: string; passengers: string; noPassengers: string;
};

const statusEn: Record<BookingStatus, string> = {
  requested: 'Awaiting confirmation', confirmed: 'Confirmed', rejected: 'Rejected', cancelled: 'Cancelled', expired: 'Expired', no_show: 'Did not board', boarded: 'On board', completed: 'Completed',
};
const statusAr: Record<BookingStatus, string> = {
  requested: 'بانتظار التأكيد', confirmed: 'مؤكد', rejected: 'مرفوض', cancelled: 'ملغي', expired: 'منتهي', no_show: 'لم يصعد', boarded: 'على متن الحافلة', completed: 'مكتمل',
};

export const SB: Record<Lang, BoardText> = {
  en: {
    title: 'Booking requests', subtitle: 'Confirm or reject what customers asked for. A request holds no seat until someone confirms it.', back: 'Back to the overview', requestsLink: 'Requests',
    service: 'Service', noService: 'No shuttle service is switched on yet.', noDay: 'No operating day has started for this date.', dayNotOpen: 'This day is not open, so nothing can be decided.',
    pending: (n) => (n === 0 ? 'No requests waiting' : n === 1 ? '1 request waiting' : `${n} requests waiting`), nothingPending: 'Nothing is waiting for a decision.',
    runTitle: (n, plate) => `${plate} · run ${n}`, driver: 'Driver', now: 'Now at', seats: 'Seats', accepting: 'Taking requests',
    notAccepting: { out_of_service: 'Not taking requests: out of service', run_closed: 'Not taking requests: this run has ended', no_stops_ahead: 'Not taking requests: no station ahead', day_closed: 'Not taking requests: the day is closed', run_not_found: 'Not taking requests' },
    hops: 'Free seats per part of the route', hopFree: 'Free', hopTaken: 'Taken',
    requests: 'Waiting for a decision', confirmed: 'Confirmed and on board', closed: 'Closed', noneConfirmed: 'No confirmed passengers on this run.', noneClosed: 'Nothing closed yet.', finishedRuns: 'Finished runs',
    passenger: 'Passenger', trip: 'Trip', seatsCol: 'Seats', requestedAt: 'Asked at', expiresAt: 'Expires', status: 'Status', actions: 'Actions', ticketsCol: 'Tickets', walkInTag: 'Walk-in', staffTag: 'Staff', phoneHidden: 'Phone hidden for your role',
    fits: (f) => `Fits: ${f} free on this part`, noFit: (f) => `Will not fit: only ${f} free`, passed: 'The bus has already left this station', previewHint: 'A hint only. The system checks again when you press Confirm.',
    confirm: 'Confirm', reject: 'Reject', cancel: 'Cancel booking', rejectReason: 'Reason (optional)', cancelReason: 'Reason', cancelHint: 'The seats are given back right away.', working: 'Working…',
    statusLabel: statusEn,
    decidedBy: (n, t) => `${n} · ${t}`, cancelledBy: (n, t) => `Cancelled by ${n} · ${t}`,
    answerTitle: 'Last answer',
    outcome: {
      confirmed: () => 'Confirmed. The seats are held and the tickets are issued.',
      rejected: () => 'Rejected. No seat was held.',
      cancelled: () => 'Cancelled. The seats are free again.',
      already_processed: (o, time) => `Already processed${o.by ? ` by ${o.by}` : ''}${o.at ? ` at ${time(o.at)}` : ''}. Nothing was changed. The screen has been refreshed.`,
      no_capacity: () => 'Not enough free seats on this part of the route any more. The request is still waiting: reject it or make room.',
      too_late: () => 'The bus has already left that station, so this request can no longer be confirmed. Reject it.',
      run_closed: () => 'This run has ended, so the request can no longer be confirmed.',
      walk_in_added: (o) => `Walk-in added${o.to ? ` to ${o.to}` : ''}: ${o.seats ?? 1} seat(s) held.`,
      walk_in_no_capacity: (o) => `Not enough seats${o.to ? ` to ${o.to}` : ''}: only ${o.free ?? 0} free.`,
    },
    updated: 'Updated', autoRefresh: 'This screen refreshes by itself every 10 seconds.', refreshNow: 'Refresh now', offline: 'You are offline. What you see may be old.',
    customerLink: 'Link for customers', customerLinkHint: 'Share this link at the station or on your page. Customers sign in, pick a bus and ask for a seat.', walkIn: 'Add a walk-in', walkInOff: 'Walk-ins are switched off for this service.', walkInHint: 'For someone standing at this station right now. They get a confirmed seat straight away.', destination: 'Going to', walkInSeats: 'Seats', walkInAdd: 'Add walk-in',
    walkInClosed: 'Walk-ins can be added only while the bus is loading and loading is open.', passengers: 'Passengers on this run', noPassengers: 'No bookings on this run yet.',
  },
  ar: {
    title: 'طلبات الحجز', subtitle: 'أكّد أو ارفض ما طلبه العملاء. الطلب لا يحجز مقعداً إلى أن يؤكده أحد.', back: 'العودة إلى اللوحة', requestsLink: 'الطلبات',
    service: 'الخدمة', noService: 'لا توجد خدمة شاتل مفعّلة بعد.', noDay: 'لم يبدأ يوم تشغيل في هذا التاريخ.', dayNotOpen: 'هذا اليوم غير مفتوح لذلك لا يمكن اتخاذ قرارات.',
    pending: (n) => (n === 0 ? 'لا طلبات بانتظار قرار' : n === 1 ? 'طلب واحد بانتظار قرار' : `${n} طلبات بانتظار قرار`), nothingPending: 'لا شيء بانتظار قرار.',
    runTitle: (n, plate) => `${plate} · الدورة ${an(n)}`, driver: 'السائق', now: 'الآن في', seats: 'المقاعد', accepting: 'يستقبل الطلبات',
    notAccepting: { out_of_service: 'لا يستقبل الطلبات: خارج الخدمة', run_closed: 'لا يستقبل الطلبات: انتهت هذه الدورة', no_stops_ahead: 'لا يستقبل الطلبات: لا توجد محطة أمامه', day_closed: 'لا يستقبل الطلبات: اليوم مغلق', run_not_found: 'لا يستقبل الطلبات' },
    hops: 'المقاعد الشاغرة لكل جزء من المسار', hopFree: 'شاغر', hopTaken: 'محجوز',
    requests: 'بانتظار قرار', confirmed: 'مؤكد وعلى المتن', closed: 'مغلق', noneConfirmed: 'لا ركاب مؤكدون في هذه الدورة.', noneClosed: 'لا شيء مغلق بعد.', finishedRuns: 'الدورات المنتهية',
    passenger: 'الراكب', trip: 'الرحلة', seatsCol: 'المقاعد', requestedAt: 'وقت الطلب', expiresAt: 'ينتهي', status: 'الحالة', actions: 'الإجراءات', ticketsCol: 'التذاكر', walkInTag: 'بدون حجز', staffTag: 'الموظفون', phoneHidden: 'رقم الهاتف مخفي لصلاحيتك',
    fits: (f) => `يتسع: ${an(f)} شاغر في هذا الجزء`, noFit: (f) => `لن يتسع: الشاغر ${an(f)} فقط`, passed: 'غادرت الحافلة هذه المحطة بالفعل', previewHint: 'مجرد إشارة. يتحقق النظام مرة أخرى عند الضغط على تأكيد.',
    confirm: 'تأكيد', reject: 'رفض', cancel: 'إلغاء الحجز', rejectReason: 'السبب (اختياري)', cancelReason: 'السبب', cancelHint: 'تعود المقاعد فوراً.', working: 'جارٍ التنفيذ…',
    statusLabel: statusAr,
    decidedBy: (n, t) => `${n} · ${t}`, cancelledBy: (n, t) => `ألغاه ${n} · ${t}`,
    answerTitle: 'آخر نتيجة',
    outcome: {
      confirmed: () => 'تم التأكيد. المقاعد محجوزة والتذاكر صادرة.',
      rejected: () => 'تم الرفض. لم يُحجز أي مقعد.',
      cancelled: () => 'تم الإلغاء. المقاعد متاحة من جديد.',
      already_processed: (o, time) => `سبق أن عولج${o.by ? ` بواسطة ${o.by}` : ''}${o.at ? ` في ${time(o.at)}` : ''}. لم يتغير شيء. تم تحديث الشاشة.`,
      no_capacity: () => 'لا توجد مقاعد كافية في هذا الجزء من المسار. الطلب ما زال بانتظار قرار: ارفضه أو وفّر مكاناً.',
      too_late: () => 'غادرت الحافلة تلك المحطة لذلك لم يعد ممكناً تأكيد هذا الطلب. ارفضه.',
      run_closed: () => 'انتهت هذه الدورة لذلك لم يعد ممكناً تأكيد الطلب.',
      walk_in_added: (o) => `أُضيف راكب بدون حجز${o.to ? ` إلى ${o.to}` : ''}: ${o.seats ?? 1} مقعد محجوز.`,
      walk_in_no_capacity: (o) => `لا توجد مقاعد كافية${o.to ? ` إلى ${o.to}` : ''}: الشاغر ${o.free ?? 0} فقط.`,
    },
    updated: 'آخر تحديث', autoRefresh: 'تتحدث هذه الشاشة تلقائياً كل 10 ثوانٍ.', refreshNow: 'تحديث الآن', offline: 'أنت غير متصل. قد تكون البيانات قديمة.',
    customerLink: 'رابط العملاء', customerLinkHint: 'شارك هذا الرابط في المحطة أو على صفحتك. يسجل العميل الدخول ويختار حافلة ويطلب مقعداً.', walkIn: 'إضافة راكب بدون حجز', walkInOff: 'الركاب بدون حجز غير مسموح بهم في هذه الخدمة.', walkInHint: 'لشخص واقف في هذه المحطة الآن. يحصل على مقعد مؤكد فوراً.', destination: 'متجه إلى', walkInSeats: 'المقاعد', walkInAdd: 'إضافة الراكب',
    walkInClosed: 'يمكن إضافة ركاب بدون حجز فقط أثناء تحميل الحافلة وطالما التحميل مفتوح.', passengers: 'ركاب هذه الدورة', noPassengers: 'لا حجوزات في هذه الدورة بعد.',
  },
};
