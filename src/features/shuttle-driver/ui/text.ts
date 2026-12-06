import { an } from '@/features/shuttle/arNum';
import type { BoardOutcome } from '../types';

/** Driver shuttle screens. Arabic first for drivers (D17). ARABIC IS A DRAFT for the named reviewer (O1/D10), same status as the rest of the driver app. */
type Lang = 'en' | 'ar';
type Strings = {
  title: string; none: string; noneBody: string; pick: string; bus: string; station: string; aboard: (n: string, cap: string) => string; state: Record<string, string>;
  openLoading: string; closeLoading: string; depart: string; arrive: string; startLoading: string; reverseAtEnd: string; working: string;
  boardTitle: string; code: string; codeHint: string; board: string; checkId: string; scan: string; stopScan: string; camera: string;
  walkTitle: string; walkTo: string; walkSeats: string; walkAdd: string; walkOff: string;
  dueTitle: string; dueNone: string; dropDue: (n: string) => string; aboardTitle: string; hereTitle: string; none2: string; seatsOf: (a: string, b: string) => string;
  alighted: (n: string) => string; nothingToAlight: string; completed: (n: string) => string;
  boardedOk: (who: string) => string; ticketOf: (n: string) => string; fullBooking: string;
  outcome: Record<BoardOutcome, string>; verdict: Record<string, string>; student: string; masarId: string; verifiedQr: string; unverified: string; expectedAt: (name: string) => string;
  errors: Record<string, string>;
};

const EN: Strings = {
  title: 'Shuttle', none: 'No shuttle bus is assigned to you', noneBody: 'When your company assigns you a bus for today it shows up here.', pick: 'Your buses', bus: 'Bus', station: 'Station',
  aboard: (n, cap) => `${n} aboard of ${cap}`,
  state: { ready: 'Ready', loading: 'Loading', in_transit: 'On the road', arrived: 'Arrived', completed: 'Finished', out_of_service: 'Out of service' },
  openLoading: 'Start loading', closeLoading: 'Close loading', depart: 'Depart', arrive: 'Arrived', startLoading: 'Start loading here', reverseAtEnd: 'Start the return run', working: 'Working…',
  boardTitle: 'Board a passenger', code: 'Ticket code', codeHint: 'Scan the QR, or type the ticket code or the MASAR ID.', board: 'Board', checkId: 'Check ID', scan: 'Scan QR', stopScan: 'Stop camera', camera: 'Camera unavailable. Type the code instead.',
  walkTitle: 'Walk-in', walkTo: 'Going to', walkSeats: 'Seats', walkAdd: 'Add and board', walkOff: 'Walk-ins are not allowed for this service.',
  dueTitle: 'Getting off here', dueNone: 'Nobody is due here.', dropDue: (n) => `Drop off ${n} here`, aboardTitle: 'On the bus', hereTitle: 'Waiting to board here', none2: 'Nobody.', seatsOf: (a, b) => `${a} of ${b} boarded`,
  alighted: (n) => `${n} got off.`, nothingToAlight: 'Nobody was due here.', completed: (n) => `${n} ride(s) finished.`,
  boardedOk: (who) => `${who} boarded.`, ticketOf: (n) => `Ticket ${n}`, fullBooking: 'All seats of this booking are on board.',
  outcome: {
    boarded: 'Boarded.', already_boarded: 'This ticket was already used.', invalid_ticket: 'This code is not a valid ticket. Ask for the ticket again.', ticket_void: 'This ticket was cancelled.',
    wrong_run: 'This ticket is for another run.', day_closed: 'Today is closed.', not_loading: 'Start loading first.', loading_closed: 'Loading is closed. Nobody can board now.',
    wrong_station: 'This passenger boards at another station.', booking_not_found: 'Booking not found.', not_walk_in: 'This booking is not a walk-in.', unknown: 'The ticket was not accepted. Try again.',
  },
  verdict: {
    booking_here: 'Has a booking from this station.', already_boarded: 'Already on board.', booking_elsewhere: 'Has a booking, but from another station.', no_booking: 'No booking for this run.',
    unknown_id: 'This ID is not registered.', qr_expired: 'The QR code expired. Ask the passenger to open it again.', not_loading: 'Start loading first.', unknown: 'Not recognised.',
  },
  student: 'Student', masarId: 'MASAR ID', verifiedQr: 'Verified QR', unverified: 'Typed ID', expectedAt: (n) => `Boards at ${n}`,
  errors: {
    shuttle_stale_state: 'The bus changed. The screen is refreshed.', shuttle_action_not_allowed: 'That is not possible in this state.', shuttle_end_of_run: 'There is no station after the last one.',
    shuttle_not_arrived: 'The bus must be at a station first.', shuttle_not_due_here: 'Some passengers are not getting off here.', shuttle_invalid_boarding: 'That passenger is not on the bus.',
    shuttle_passengers_aboard: 'Passengers are still on board. Drop them off first.', shuttle_not_aboard: 'That passenger is not on the bus.', shuttle_walkin_off: 'Walk-ins are not allowed for this service.',
    shuttle_full: 'No free seats on that part of the route.', shuttle_station_passed: 'The bus already passed that station.', shuttle_invalid_seats: 'That number of seats is not allowed.', shuttle_invalid_arrival: 'Check the arrival time.',
    forbidden: 'You cannot do that.', not_found: 'Not found. The screen is refreshed.', validation: 'Check the details and try again.', rate_limited: 'Too many attempts. Wait a minute.', unauthenticated: 'Sign in again to continue.',
    shuttle_not_in_plan: 'The shuttle is not available right now.',
  },
};

const AR: Strings = {
  title: 'الشاتل', none: 'لا توجد حافلة شاتل مسندة إليك', noneBody: 'عندما تسند لك الشركة حافلة لليوم ستظهر هنا.', pick: 'حافلاتك', bus: 'الحافلة', station: 'المحطة',
  aboard: (n, cap) => `${an(n)} على متنها من ${an(cap)}`,
  state: { ready: 'جاهزة', loading: 'تحميل', in_transit: 'على الطريق', arrived: 'وصلت', completed: 'انتهت', out_of_service: 'خارج الخدمة' },
  openLoading: 'ابدأ التحميل', closeLoading: 'أغلق التحميل', depart: 'انطلق', arrive: 'وصلنا', startLoading: 'ابدأ التحميل هنا', reverseAtEnd: 'ابدأ رحلة العودة', working: 'جارٍ التنفيذ…',
  boardTitle: 'صعود راكب', code: 'رمز التذكرة', codeHint: 'امسح رمز QR أو اكتب رمز التذكرة أو رقم مسار.', board: 'صعود', checkId: 'تحقق من الهوية', scan: 'مسح QR', stopScan: 'إيقاف الكاميرا', camera: 'الكاميرا غير متاحة. اكتب الرمز.',
  walkTitle: 'راكب بدون حجز', walkTo: 'إلى', walkSeats: 'المقاعد', walkAdd: 'أضف واصعد', walkOff: 'الركاب بدون حجز غير مسموح بهم في هذه الخدمة.',
  dueTitle: 'ينزلون هنا', dueNone: 'لا أحد ينزل هنا.', dropDue: (n) => `أنزل ${an(n)} هنا`, aboardTitle: 'على الحافلة', hereTitle: 'بانتظار الصعود هنا', none2: 'لا أحد.', seatsOf: (a, b) => `صعد ${an(a)} من ${an(b)}`,
  alighted: (n) => `نزل ${an(n)}.`, nothingToAlight: 'لا أحد كان سينزل هنا.', completed: (n) => `انتهت ${an(n)} رحلة.`,
  boardedOk: (who) => `صعد ${who}.`, ticketOf: (n) => `تذكرة ${an(n)}`, fullBooking: 'كل مقاعد هذا الحجز على الحافلة.',
  outcome: {
    boarded: 'تم الصعود.', already_boarded: 'استُخدمت هذه التذكرة من قبل.', invalid_ticket: 'هذا الرمز ليس تذكرة صالحة. اطلب التذكرة مرة أخرى.', ticket_void: 'أُلغيت هذه التذكرة.',
    wrong_run: 'هذه التذكرة لدورة أخرى.', day_closed: 'اليوم مغلق.', not_loading: 'ابدأ التحميل أولاً.', loading_closed: 'أُغلق التحميل. لا يمكن لأحد الصعود الآن.',
    wrong_station: 'هذا الراكب يصعد من محطة أخرى.', booking_not_found: 'الحجز غير موجود.', not_walk_in: 'هذا الحجز ليس لراكب بدون حجز.', unknown: 'لم تُقبل التذكرة. حاول مرة أخرى.',
  },
  verdict: {
    booking_here: 'لديه حجز من هذه المحطة.', already_boarded: 'على الحافلة بالفعل.', booking_elsewhere: 'لديه حجز لكن من محطة أخرى.', no_booking: 'لا يوجد حجز لهذه الرحلة.',
    unknown_id: 'هذه الهوية غير مسجلة.', qr_expired: 'انتهت صلاحية رمز QR. اطلب من الراكب فتحه مرة أخرى.', not_loading: 'ابدأ التحميل أولاً.', unknown: 'غير معروف.',
  },
  student: 'الطالب', masarId: 'رقم مسار', verifiedQr: 'QR موثّق', unverified: 'هوية مكتوبة', expectedAt: (n) => `يصعد من ${n}`,
  errors: {
    shuttle_stale_state: 'تغيّرت حالة الحافلة. تم تحديث الشاشة.', shuttle_action_not_allowed: 'غير ممكن في هذه الحالة.', shuttle_end_of_run: 'لا توجد محطة بعد الأخيرة.',
    shuttle_not_arrived: 'يجب أن تكون الحافلة في محطة أولاً.', shuttle_not_due_here: 'بعض الركاب لا ينزلون هنا.', shuttle_invalid_boarding: 'هذا الراكب ليس على الحافلة.',
    shuttle_passengers_aboard: 'ما زال هناك ركاب على الحافلة. أنزلهم أولاً.', shuttle_not_aboard: 'هذا الراكب ليس على الحافلة.', shuttle_walkin_off: 'الركاب بدون حجز غير مسموح بهم في هذه الخدمة.',
    shuttle_full: 'لا توجد مقاعد شاغرة في هذا الجزء من الطريق.', shuttle_station_passed: 'تجاوزت الحافلة تلك المحطة.', shuttle_invalid_seats: 'عدد المقاعد هذا غير مسموح.', shuttle_invalid_arrival: 'راجع وقت الوصول.',
    forbidden: 'لا يمكنك تنفيذ ذلك.', not_found: 'غير موجود. تم تحديث الشاشة.', validation: 'راجع البيانات وحاول مرة أخرى.', rate_limited: 'محاولات كثيرة. انتظر دقيقة.', unauthenticated: 'سجّل الدخول مرة أخرى للمتابعة.',
    shuttle_not_in_plan: 'خدمة الشاتل غير متاحة الآن.',
  },
};

export const DST: Record<Lang, Strings> = { en: EN, ar: AR };
export const driverShuttleError = (lang: Lang, code: string, detail?: string): string => {
  const m = DST[lang].errors;
  return m[detail ?? ''] ?? m[code] ?? (lang === 'ar' ? 'حدث خطأ. حاول مرة أخرى.' : 'Something went wrong. Try again.');
};
