import { an } from '@/features/shuttle/arNum';
import type { Lang } from '@/features/dashboard/messages';
import type { ActionOutcome } from '@/features/dashboard/form-state';

/** Names a segment (hop) by its stations, e.g. "Gate → Mall". */
export type SegName = (i: number) => string;
type Say = (o: ActionOutcome, seg: SegName) => string;

export const OUTCOME_TONE: Record<string, 'success' | 'warning'> = {
  driver_replaced: 'success', vehicle_replaced: 'success', halted: 'success', resumed: 'success', moved: 'success',
};

export const ASSIGN: Record<Lang, {
  title: string; intro: string; back: string; service: string; noService: string; noDay: string; dayNotOpen: string; noSessions: string; bus: string; driver: string; state: string; station: string;
  halted: string; haltedNote: string; history: string; noHistory: string; from: string; to: string; since: string; now: string; reason: string; working: string; noOptions: string;
  state_: Record<string, string>;
  driverSwap: { summary: string; hint: string; pick: string; submit: string };
  busSwap: { summary: string; hint: string; pick: string; submit: string };
  halt: { summary: string; hint: string; submit: string };
  resume: { summary: string; hint: string; pick: string; submit: string };
  move: { summary: string; hint: string; pick: string; submit: string };
  outcome: Record<string, Say>;
}> = {
  en: {
    title: 'Drivers and buses', intro: 'Replace a driver or a bus during the day, and handle a bus that broke down on the road. Every change is kept in the history.', back: 'Back to the overview',
    service: 'Service', noService: 'No active shuttle service yet.', noDay: 'No shuttle day has been started for this date.', dayNotOpen: 'This day is not open, so nothing can be changed.', noSessions: 'No bus is running today.',
    bus: 'Bus', driver: 'Driver', state: 'State', station: 'Now at', halted: 'Halted on the road', haltedNote: 'The bus broke down between two stations. Its passengers are still aboard. Send a replacement bus to continue the trip.',
    history: 'Assignment history', noHistory: 'No changes yet.', from: 'From', to: 'Until', since: 'Since', now: 'now', reason: 'Reason', working: 'Working…', noOptions: 'Nothing available to pick right now.',
    state_: { ready: 'Ready', loading: 'Loading', in_transit: 'On the road', arrived: 'Arrived', completed: 'Finished', out_of_service: 'Out of service' },
    driverSwap: { summary: 'Replace the driver', hint: 'The new driver takes over this bus at once. Bookings and tickets are not touched.', pick: 'New driver', submit: 'Replace the driver' },
    busSwap: { summary: 'Replace the bus here', hint: 'Only while the bus stands at a station. Passengers, bookings and tickets move to the new bus. The new bus must have enough seats for every hop ahead.', pick: 'New bus', submit: 'Replace the bus' },
    halt: { summary: 'Bus broke down on the road', hint: 'Use this only when the bus cannot continue and is between two stations. Passengers stay on the trip. Only an owner or manager can do this.', submit: 'Mark the bus as halted' },
    resume: { summary: 'Send a replacement bus', hint: 'The replacement bus continues the same trip from where it stopped, with the same driver and the same passengers.', pick: 'Replacement bus', submit: 'Continue the trip' },
    move: { summary: 'Move to another run', hint: 'Moves this confirmed booking to another run of the same direction today. The ticket stays valid.', pick: 'Run', submit: 'Move the booking' },
    outcome: {
      driver_replaced: () => 'Driver replaced. The new driver now sees this bus and the old one loses access.',
      vehicle_replaced: (o) => `Bus replaced. ${o.n ?? 0} booking${o.n === 1 ? '' : 's'} moved with it and the tickets stay valid.`,
      vehicle_no_capacity: (o, seg) => `The new bus has ${o.seats ?? 0} seats, but more are confirmed on: ${(o.segs ?? []).map(seg).join(', ')}. ${(o.over ?? []).length} booking${(o.over ?? []).length === 1 ? '' : 's'} on those hops. Move or cancel some, then try again. Nothing was changed.`,
      already_replaced: () => 'This bus was already replaced. Reload to see the new one.',
      halted: (o) => `Bus marked as halted. ${o.n ?? 0} passenger booking${o.n === 1 ? '' : 's'} still aboard. Send a replacement bus to continue.`,
      already_halted: () => 'This bus is already marked as halted.',
      not_in_transit: (o) => `The bus is not on the road any more (now: ${o.state ?? ''}). Use "Replace the bus here" instead.`,
      resumed: (o) => `Replacement bus is on its way. ${o.n ?? 0} booking${o.n === 1 ? '' : 's'} continue the trip with their tickets.`,
      resume_no_capacity: (o, seg) => `The replacement bus has ${o.seats ?? 0} seats, but more are confirmed on: ${(o.segs ?? []).map(seg).join(', ')}. Move or cancel some bookings, or pick a bigger bus. Nothing was changed.`,
      moved: () => 'Booking moved. The ticket stays valid.',
      already_there: () => 'The booking is already on that run.',
      not_confirmed: () => 'Only a confirmed booking that has not boarded can be moved.',
      run_closed: () => 'That run no longer takes passengers.',
      too_late: () => 'That bus has already left the passenger’s boarding station.',
      move_no_capacity: (_o, seg) => `Not enough free seats on the other run: ${(_o.segs ?? []).map(seg).join(', ')}.`,
      unknown_outcome: () => 'The server answered in a way this screen does not know. Reload and check the state.',
    },
  },
  ar: {
    title: 'السائقون والحافلات', intro: 'استبدل سائقاً أو حافلة أثناء اليوم، وتعامل مع حافلة تعطلت على الطريق. كل تغيير يُحفظ في السجل.', back: 'العودة إلى اللوحة',
    service: 'الخدمة', noService: 'لا توجد خدمة شاتل نشطة بعد.', noDay: 'لم يبدأ يوم شاتل لهذا التاريخ.', dayNotOpen: 'هذا اليوم غير مفتوح لذلك لا يمكن تغيير شيء.', noSessions: 'لا توجد حافلة تعمل اليوم.',
    bus: 'الحافلة', driver: 'السائق', state: 'الحالة', station: 'الآن في', halted: 'متوقفة على الطريق', haltedNote: 'تعطلت الحافلة بين محطتين وركابها ما زالوا على متنها. أرسل حافلة بديلة لمتابعة الرحلة.',
    history: 'سجل التعيينات', noHistory: 'لا توجد تغييرات بعد.', from: 'من', to: 'حتى', since: 'منذ', now: 'الآن', reason: 'السبب', working: 'جارٍ العمل…', noOptions: 'لا يوجد ما يمكن اختياره الآن.',
    state_: { ready: 'جاهزة', loading: 'تحميل', in_transit: 'على الطريق', arrived: 'وصلت', completed: 'انتهت', out_of_service: 'خارج الخدمة' },
    driverSwap: { summary: 'استبدال السائق', hint: 'يتولى السائق الجديد هذه الحافلة فوراً. الحجوزات والتذاكر لا تتغير.', pick: 'السائق الجديد', submit: 'استبدال السائق' },
    busSwap: { summary: 'استبدال الحافلة هنا', hint: 'فقط والحافلة واقفة في محطة. ينتقل الركاب والحجوزات والتذاكر إلى الحافلة الجديدة. يجب أن تتسع لكل المقاطع القادمة.', pick: 'الحافلة الجديدة', submit: 'استبدال الحافلة' },
    halt: { summary: 'تعطلت الحافلة على الطريق', hint: 'استخدمه فقط عندما لا تستطيع الحافلة المتابعة وهي بين محطتين. يبقى الركاب في الرحلة. للمالك أو المدير فقط.', submit: 'تسجيل الحافلة كمتوقفة' },
    resume: { summary: 'إرسال حافلة بديلة', hint: 'تتابع الحافلة البديلة الرحلة نفسها من حيث توقفت بنفس السائق ونفس الركاب.', pick: 'الحافلة البديلة', submit: 'متابعة الرحلة' },
    move: { summary: 'نقل إلى دورة أخرى', hint: 'ينقل هذا الحجز المؤكد إلى دورة أخرى بنفس الاتجاه اليوم. تبقى التذكرة صالحة.', pick: 'الدورة', submit: 'نقل الحجز' },
    outcome: {
      driver_replaced: () => 'تم استبدال السائق. يرى السائق الجديد هذه الحافلة ويفقد القديم الوصول.',
      vehicle_replaced: (o) => `تم استبدال الحافلة. انتقل ${an(o.n ?? 0)} حجز معها وتبقى التذاكر صالحة.`,
      vehicle_no_capacity: (o, seg) => `الحافلة الجديدة بها ${an(o.seats ?? 0)} مقعداً، لكن المؤكد أكثر على: ${(o.segs ?? []).map(seg).join('، ')}. عدد الحجوزات على هذه المقاطع ${(o.over ?? []).length}. انقل بعضها أو ألغها ثم حاول مجدداً. لم يتغير شيء.`,
      already_replaced: () => 'تم استبدال هذه الحافلة من قبل. أعد تحميل الصفحة لرؤية الجديدة.',
      halted: (o) => `تم تسجيل الحافلة كمتوقفة. ${an(o.n ?? 0)} حجز ما زال على متنها. أرسل حافلة بديلة للمتابعة.`,
      already_halted: () => 'هذه الحافلة مسجلة كمتوقفة بالفعل.',
      not_in_transit: (o) => `لم تعد الحافلة على الطريق (الحالة: ${o.state ?? ''}). استخدم «استبدال الحافلة هنا».`,
      resumed: (o) => `الحافلة البديلة في الطريق. يتابع ${an(o.n ?? 0)} حجز الرحلة بتذاكرهم.`,
      resume_no_capacity: (o, seg) => `الحافلة البديلة بها ${an(o.seats ?? 0)} مقعداً، لكن المؤكد أكثر على: ${(o.segs ?? []).map(seg).join('، ')}. انقل بعض الحجوزات أو ألغها أو اختر حافلة أكبر. لم يتغير شيء.`,
      moved: () => 'تم نقل الحجز. تبقى التذكرة صالحة.',
      already_there: () => 'الحجز موجود على هذه الدورة بالفعل.',
      not_confirmed: () => 'يمكن نقل الحجز المؤكد الذي لم يصعد بعد فقط.',
      run_closed: () => 'هذه الدورة لم تعد تقبل ركاباً.',
      too_late: () => 'غادرت تلك الحافلة محطة صعود الراكب بالفعل.',
      move_no_capacity: (o, seg) => `لا توجد مقاعد حرة كافية في الدورة الأخرى: ${(o.segs ?? []).map(seg).join('، ')}.`,
      unknown_outcome: () => 'أجاب الخادم بشكل لا تعرفه هذه الشاشة. أعد التحميل وتحقق من الحالة.',
    },
  },
};
