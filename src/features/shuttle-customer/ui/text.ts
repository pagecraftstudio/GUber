import { an } from '@/features/shuttle/arNum';
/** Customer shuttle screens. English: sentence case, verb-first buttons. ARABIC IS A DRAFT for the named reviewer (O1/D10), same as the subscription screens. */
const ERR_EN: Record<string, string> = {
  shuttle_not_accepting_day_closed: 'This shuttle is closed for today.', shuttle_not_accepting_run_closed: 'This bus has finished its run. Pick another bus.',
  shuttle_not_accepting_out_of_service: 'This bus is out of service right now. Pick another bus.', shuttle_not_accepting_no_stops_ahead: 'This bus has no station left to board at.',
  shuttle_station_passed: 'The bus has already left that station. Pick a station ahead of the bus.', shuttle_full: 'Not enough free seats on that part of the route. Try fewer seats or another bus.',
  shuttle_too_many_open: 'You already have several requests waiting. Wait for an answer or cancel one.', shuttle_invalid_seats: 'That number of seats is not allowed.',
  shuttle_invalid_stations: 'Pick a boarding station and a later destination.', phone_taken_in_company: 'This phone number belongs to another account of this company. Use your own number.',
  invalid_phone: 'Enter a valid phone number.', shuttle_tickets_unavailable: 'Tickets are available once your booking is confirmed.',
  rate_limited: 'Too many attempts. Try again in a minute.', not_found: 'We could not find that. Refresh the page and try again.', validation: 'Check the details and try again.',
  forbidden: 'You cannot do that.', unauthenticated: 'Sign in again to continue.', shuttle_not_in_plan: 'The shuttle is not available right now.',
  captcha_required: 'Please complete the security check, then try again.', captcha_invalid: 'The security check expired or failed. Complete it again and retry.',
  captcha_unavailable: 'The security check is unavailable right now. Please try again in a moment.',
};
const ERR_AR: Record<string, string> = {
  shuttle_not_accepting_day_closed: 'هذه الخدمة مغلقة اليوم.', shuttle_not_accepting_run_closed: 'أنهت هذه الحافلة دورتها. اختر حافلة أخرى.',
  shuttle_not_accepting_out_of_service: 'هذه الحافلة خارج الخدمة الآن. اختر حافلة أخرى.', shuttle_not_accepting_no_stops_ahead: 'لا توجد محطة أمام هذه الحافلة للركوب منها.',
  shuttle_station_passed: 'غادرت الحافلة تلك المحطة بالفعل. اختر محطة أمام الحافلة.', shuttle_full: 'لا توجد مقاعد كافية في هذا الجزء من المسار. جرّب عدد مقاعد أقل أو حافلة أخرى.',
  shuttle_too_many_open: 'لديك عدة طلبات بانتظار الرد. انتظر الرد أو ألغِ أحدها.', shuttle_invalid_seats: 'عدد المقاعد هذا غير مسموح.',
  shuttle_invalid_stations: 'اختر محطة ركوب ثم وجهة بعدها.', phone_taken_in_company: 'رقم الهاتف هذا يخص حساباً آخر لدى هذه الشركة. استخدم رقمك الخاص.',
  invalid_phone: 'أدخل رقم هاتف صحيحاً.', shuttle_tickets_unavailable: 'تتوفر التذاكر بعد تأكيد حجزك.',
  rate_limited: 'محاولات كثيرة. حاول بعد دقيقة.', not_found: 'لم نجد ذلك. حدّث الصفحة وحاول مرة أخرى.', validation: 'راجع البيانات وحاول مرة أخرى.',
  forbidden: 'لا يمكنك تنفيذ ذلك.', unauthenticated: 'سجّل الدخول مرة أخرى للمتابعة.', shuttle_not_in_plan: 'خدمة الشاتل غير متاحة الآن.',
  captcha_required: 'أكمل التحقق الأمني ثم حاول مرة أخرى.', captcha_invalid: 'انتهت صلاحية التحقق الأمني أو فشل. أكمله من جديد وأعد المحاولة.',
  captcha_unavailable: 'التحقق الأمني غير متاح الآن. حاول بعد قليل.',
};
export const shuttleErrorText = (lang: 'en' | 'ar', code: string, detail?: string): string => {
  const m = lang === 'ar' ? ERR_AR : ERR_EN;
  return m[detail ?? ''] ?? m[code] ?? (lang === 'ar' ? 'حدث خطأ. حاول مرة أخرى.' : 'Something went wrong. Try again.');
};

export const CT = {
  en: {
    // request page
    title: 'Ride the campus shuttle', intro: 'Pick a bus, where you get on and where you get off. The company confirms your request. Until then it is not a seat.',
    noDay: 'The shuttle is not running today.', noBus: 'No bus is taking requests right now. Check again soon.', bus: (n: number) => `Bus ${n}`, nowAt: (s: string) => `Now at ${s}`,
    notTaking: 'Not taking requests', pickBus: 'Which bus', from: 'Get on at', to: 'Get off at', pickFrom: 'Choose a station', pickTo: 'Choose a destination', seats: 'Seats', free: (n: number) => `${n} free`,
    fullName: 'Your name', phone: 'Phone number', phoneHint: 'The company calls this number if they need to reach you.', send: 'Send request', sending: 'Sending…',
    ttl: (m: number) => `If nobody answers in ${m} minutes the request expires.`, myBookings: 'My shuttle requests', back: 'My bookings', language: 'العربية',
    noFrom: 'No station left to get on at.', 
    // list page
    listTitle: 'My shuttle requests', listIntro: 'A request is not a confirmed seat. Show your ticket only once it says Confirmed.', none: 'No shuttle requests yet.', askAgain: 'Ask for a ride',
    status: { requested: 'Waiting for the company', confirmed: 'Confirmed', rejected: 'Not accepted', cancelled: 'Cancelled', expired: 'Expired', no_show: 'You did not board', boarded: 'On board', completed: 'Completed' } as Record<string, string>,
    notSeat: 'Not a confirmed seat yet. The company is deciding.', seatsOf: (n: number) => (n === 1 ? '1 seat' : `${n} seats`), tripLine: (a: string, b: string) => `${a} → ${b}`,
    cancel: 'Cancel request', cancelConfirmed: 'Cancel booking', cancelling: 'Cancelling…', cancelled: 'Cancelled.', alreadyProcessed: 'This booking could not be cancelled any more. The list is updated.',
    showTickets: 'Show my tickets', hideTickets: 'Hide tickets', loading: 'Loading…', ticketN: (n: number) => `Seat ${n}`, qrAlt: 'Your shuttle ticket QR code', boardedTicket: 'Used',
    qrHint: 'Show this code to the driver. Opening it again makes the old code stop working, so do not rely on a photo.', refreshes: 'This page refreshes by itself while a request is waiting.',
    sentTitle: 'Request sent', sentText: 'The company will confirm it. It is not a seat until then.', trackIt: 'Track your request',
  },
  ar: {
    title: 'اركب شاتل الجامعة', intro: 'اختر الحافلة ومحطة الصعود ومحطة النزول. تؤكد الشركة طلبك. وحتى ذلك الحين ليس مقعداً مؤكداً.',
    noDay: 'الشاتل لا يعمل اليوم.', noBus: 'لا توجد حافلة تستقبل الطلبات الآن. تحقق مرة أخرى بعد قليل.', bus: (n: number) => `الحافلة ${an(n)}`, nowAt: (s: string) => `الآن في ${s}`,
    notTaking: 'لا تستقبل الطلبات', pickBus: 'أي حافلة', from: 'الركوب من', to: 'النزول في', pickFrom: 'اختر محطة', pickTo: 'اختر الوجهة', seats: 'المقاعد', free: (n: number) => `${an(n)} شاغر`,
    fullName: 'اسمك', phone: 'رقم الهاتف', phoneHint: 'تتصل بك الشركة على هذا الرقم عند الحاجة.', send: 'إرسال الطلب', sending: 'جارٍ الإرسال…',
    ttl: (m: number) => `إذا لم يرد أحد خلال ${an(m)} دقيقة ينتهي الطلب.`, myBookings: 'طلبات الشاتل الخاصة بي', back: 'حجوزاتي', language: 'English',
    noFrom: 'لا توجد محطة متبقية للركوب منها.',
    listTitle: 'طلبات الشاتل الخاصة بي', listIntro: 'الطلب ليس مقعداً مؤكداً. اعرض تذكرتك فقط بعد أن تصبح الحالة «مؤكد».', none: 'لا توجد طلبات شاتل بعد.', askAgain: 'اطلب رحلة',
    status: { requested: 'بانتظار الشركة', confirmed: 'مؤكد', rejected: 'غير مقبول', cancelled: 'ملغي', expired: 'منتهي', no_show: 'لم تركب', boarded: 'على متن الحافلة', completed: 'مكتمل' } as Record<string, string>,
    notSeat: 'ليس مقعداً مؤكداً بعد. الشركة تنظر في الطلب.', seatsOf: (n: number) => (n === 1 ? 'مقعد واحد' : `${n} مقاعد`), tripLine: (a: string, b: string) => `${a} ← ${b}`,
    cancel: 'إلغاء الطلب', cancelConfirmed: 'إلغاء الحجز', cancelling: 'جارٍ الإلغاء…', cancelled: 'تم الإلغاء.', alreadyProcessed: 'لم يعد ممكناً إلغاء هذا الحجز. تم تحديث القائمة.',
    showTickets: 'اعرض تذاكري', hideTickets: 'إخفاء التذاكر', loading: 'جارٍ التحميل…', ticketN: (n: number) => `المقعد ${an(n)}`, qrAlt: 'رمز QR لتذكرة الشاتل', boardedTicket: 'مستخدمة',
    qrHint: 'اعرض هذا الرمز على السائق. عند فتحه مرة أخرى يتوقف الرمز القديم عن العمل، لذلك لا تعتمد على لقطة شاشة.', refreshes: 'تتحدث هذه الصفحة تلقائياً ما دام هناك طلب بانتظار الرد.',
    sentTitle: 'تم إرسال الطلب', sentText: 'ستؤكده الشركة. ولا يُعد مقعداً قبل ذلك.', trackIt: 'تابع طلبك',
  },
} as const;
