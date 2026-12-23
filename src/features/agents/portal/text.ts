import type { Lang } from '@/ds/format';

/** Agent portal copy. Arabic is Egyptian colloquial and still needs a native review. Functions handle plurals and sentences with values. */
const en = {
  nav: { label: 'Agent', overview: 'Overview', agreements: 'Agreements', sell: 'Sell', sales: 'Sales', money: 'Money', reports: 'Reports', branches: 'Branches', team: 'Team', signOut: 'Sign out', language: 'Language', switchTo: 'العربية' },
  roles: { owner: 'Owner', manager: 'Manager', accountant: 'Accountant', sales_agent: 'Sales agent' } as Record<string, string>,
  notice: {
    saved: 'Saved.', done: 'Done.',
    exists: 'That person is already on the team.',
    missing: 'No account found with that email. Ask them to register first.',
    rule: 'That change is not allowed. An agent needs at least one active owner, and only an owner can change owners.',
    saleRule: "That is not possible in the sale's current state.", saleMissing: 'Sale not found.',
    error: 'That could not be saved. Check the details and try again.', saleError: 'That could not be done. Try again.',
  },
  common: { active: 'Active', inactive: 'Inactive', disabled: 'Disabled', save: 'Save', egp: 'EGP', route: 'route', routes: 'routes', seat: 'seat', seats: 'seats' },
  overview: {
    signedIn: (role: string, manage: boolean) => `You are signed in as ${role}. You can ${manage ? 'manage branches and your team' : 'view branches'}.`,
    soonTitle: 'Selling trips comes next', soonBody: 'Trip search, bookings and tickets will appear here once your company agreements are set up.',
  },
  branches: {
    title: 'Branches', name: 'Branch name', phone: 'Phone', city: 'City', governorate: 'Governorate', address: 'Address', status: 'Status', saveBranch: 'Save branch', addBranch: 'Add branch', addTitle: 'Add a branch',
    loadFail: 'Branches could not be loaded', none: 'No branches yet', noneManage: 'Add your first branch below.', noneView: 'No branch is assigned to you yet. Ask your manager.', inactiveTag: '· inactive',
  },
  team: {
    title: 'Team', email: 'Account email', emailHint: 'They must already have an account.', role: 'Role', status: 'Status', add: 'Add to team', loadFail: 'The team could not be loaded',
    worksIn: 'Works in these branches', saveBranches: 'Save branches', addBranchFirst: 'Add a branch first.', everyBranch: 'Works in every branch.',
  },
  agreements: {
    title: 'Agreements', loadFail: 'Agreements could not be loaded', none: 'No agreements yet', noneBody: 'MALAKY proposes an agreement with each company. It appears here and becomes active when the company accepts.',
    state: { proposed: 'Waiting for the company', active: 'Active', suspended: 'Suspended', terminated: 'Ended', declined: 'Declined' } as Record<string, string>,
    summary: (rate: string, modes: string, cycle: string, n: number) => `Commission ${rate} · ${modes} · settled ${cycle} · ${n} ${n === 1 ? 'route' : 'routes'}`,
  },
  sales: {
    title: 'Sales', loadFail: 'Sales could not be loaded', none: 'No sales yet', noneBody: 'Booking requests you create appear here with their payment and refund state.',
    status: { pending_approval: 'Waiting for the company', approved_awaiting_payment: 'Approved, waiting for payment', confirmed: 'Paid and confirmed', rejected: 'Rejected', expired: 'Expired', cancelled: 'Cancelled' } as Record<string, string>,
    prepaid: 'Prepaid wallet', cash: 'Cash', heldUntil: (d: string) => `Seats held until ${d}.`, companyNote: 'Company note:',
    refund: (status: string, allowed: string, hours: number) => `Refund ${status}. Policy allows ${allowed} (${hours} h before departure).`,
    refundStatus: { requested: 'requested, waiting for the company', approved: 'approved', rejected: 'rejected', processing: 'processing', completed: 'completed', failed: 'failed' } as Record<string, string>,
    receipt: 'Receipt no.', recordCash: 'Record cash', cancelRequest: 'Cancel request', reason: 'Reason', refundReason: 'Refund reason', requestRefund: 'Request refund',
  },
  money: {
    title: 'Money', wallets: 'Wallets', walletsFail: 'Wallets could not be loaded', noWallet: 'No wallet yet', noWalletBody: 'MALAKY records a top-up you paid to a company; the wallet then appears here.',
    avail: (a: string, r: string) => `Available ${a} · Reserved ${r}`,
    settlements: 'Settlements', settlementsFail: 'Settlements could not be loaded', noSettle: 'No settlements yet', noSettleBody: 'The company settles your sales per period. Each settlement shows what you owe or are owed.',
    line: (g: string, c: string, net: string) => `Sales ${g} · Commission ${c} · ${net}`, owe: (v: string) => `You owe ${v}`, owed: (v: string) => `You are owed ${v}`, ref: 'Ref',
  },
  sell: {
    title: 'Sell a trip', loadFail: 'Trips could not be loaded', none: 'No trips to sell', noneBody: 'Trips appear here once a company agreement is active and the company has scheduled trips on the agreed routes.',
    branchFirst: 'Add a branch first', branchFirstBody: 'Every sale is recorded for one of your branches.', trip: 'Trip', branch: 'Branch', name: 'Customer name', phone: 'Customer phone', seats: 'Seats', payment: 'Payment',
    cashOpt: 'Cash, collected by the branch', prepaidOpt: 'Prepaid wallet', send: 'Send to the company', free: (n: number) => `${n} free`,
  },
  tickets: {
    show: 'Show tickets', showNew: 'Show new tickets', unavailable: 'Tickets are not available for this sale.', replaced: 'Showing tickets again makes the earlier QR codes stop working.',
    ticket: (i: number) => `Ticket ${i}`, boarded: ' · boarded',
  },
  reports: { title: 'Reports' },
};

export type AgentText = typeof en;

const ar: AgentText = {
  nav: { label: 'الوكيل', overview: 'الرئيسية', agreements: 'الاتفاقيات', sell: 'بيع', sales: 'المبيعات', money: 'الفلوس', reports: 'التقارير', branches: 'الفروع', team: 'الفريق', signOut: 'تسجيل الخروج', language: 'اللغة', switchTo: 'English' },
  roles: { owner: 'مالك', manager: 'مدير', accountant: 'محاسب', sales_agent: 'مندوب مبيعات' },
  notice: {
    saved: 'اتحفظ.', done: 'تمام.',
    exists: 'الشخص ده موجود في الفريق بالفعل.',
    missing: 'مفيش حساب بالإيميل ده. اطلب منه يسجّل الأول.',
    rule: 'التعديل ده مش مسموح. لازم يفضل للوكيل مالك واحد نشط على الأقل، والمالك بس هو اللي يغيّر المالكين.',
    saleRule: 'ده مش ممكن في حالة البيعة دلوقتي.', saleMissing: 'البيعة مش موجودة.',
    error: 'ماقدرناش نحفظ. راجع البيانات وجرّب تاني.', saleError: 'ماقدرناش ننفّذ ده. جرّب تاني.',
  },
  common: { active: 'نشط', inactive: 'غير نشط', disabled: 'موقوف', save: 'حفظ', egp: 'ج.م', route: 'خط', routes: 'خطوط', seat: 'كرسي', seats: 'كراسي' },
  overview: {
    signedIn: (role, manage) => `إنت داخل بصفة ${role}. تقدر ${manage ? 'تدير الفروع والفريق' : 'تشوف الفروع'}.`,
    soonTitle: 'بيع الرحلات جاي بعد كده', soonBody: 'البحث عن الرحلات والحجوزات والتذاكر هتظهر هنا أول ما اتفاقيات شركتك تتجهّز.',
  },
  branches: {
    title: 'الفروع', name: 'اسم الفرع', phone: 'التليفون', city: 'المدينة', governorate: 'المحافظة', address: 'العنوان', status: 'الحالة', saveBranch: 'حفظ الفرع', addBranch: 'إضافة فرع', addTitle: 'إضافة فرع',
    loadFail: 'ماقدرناش نحمّل الفروع', none: 'مفيش فروع لسه', noneManage: 'ضيف أول فرع من تحت.', noneView: 'مفيش فرع متعيّن ليك لسه. كلّم المدير.', inactiveTag: '· غير نشط',
  },
  team: {
    title: 'الفريق', email: 'إيميل الحساب', emailHint: 'لازم يكون عنده حساب بالفعل.', role: 'الدور', status: 'الحالة', add: 'إضافة للفريق', loadFail: 'ماقدرناش نحمّل الفريق',
    worksIn: 'بيشتغل في الفروع دي', saveBranches: 'حفظ الفروع', addBranchFirst: 'ضيف فرع الأول.', everyBranch: 'بيشتغل في كل الفروع.',
  },
  agreements: {
    title: 'الاتفاقيات', loadFail: 'ماقدرناش نحمّل الاتفاقيات', none: 'مفيش اتفاقيات لسه', noneBody: 'مالكي بيقترح اتفاقية مع كل شركة. بتظهر هنا وبتبقى نشطة لما الشركة توافق.',
    state: { proposed: 'مستنية الشركة', active: 'نشطة', suspended: 'موقوفة', terminated: 'منتهية', declined: 'مرفوضة' },
    summary: (rate, modes, cycle, n) => `العمولة ${rate} · ${modes} · التسوية ${cycle} · ${n} ${n === 1 ? 'خط' : 'خطوط'}`,
  },
  sales: {
    title: 'المبيعات', loadFail: 'ماقدرناش نحمّل المبيعات', none: 'مفيش مبيعات لسه', noneBody: 'طلبات الحجز اللي بتعملها بتظهر هنا مع حالة الدفع والاسترداد.',
    status: { pending_approval: 'مستنية الشركة', approved_awaiting_payment: 'اتوافق عليها، مستنية الدفع', confirmed: 'اتدفعت واتأكدت', rejected: 'اترفضت', expired: 'انتهت', cancelled: 'اتلغت' },
    prepaid: 'محفظة مدفوعة مقدّم', cash: 'كاش', heldUntil: (d) => `الكراسي محجوزة لحد ${d}.`, companyNote: 'ملاحظة الشركة:',
    refund: (status, allowed, hours) => `الاسترداد ${status}. السياسة بتسمح بـ ${allowed} (قبل الرحلة بـ ${hours} ساعة).`,
    refundStatus: { requested: 'اتطلب، مستني الشركة', approved: 'اتوافق عليه', rejected: 'اترفض', processing: 'جاري التنفيذ', completed: 'اتم', failed: 'فشل' },
    receipt: 'رقم الإيصال', recordCash: 'تسجيل الكاش', cancelRequest: 'إلغاء الطلب', reason: 'السبب', refundReason: 'سبب الاسترداد', requestRefund: 'طلب استرداد',
  },
  money: {
    title: 'الفلوس', wallets: 'المحافظ', walletsFail: 'ماقدرناش نحمّل المحافظ', noWallet: 'مفيش محفظة لسه', noWalletBody: 'مالكي بيسجّل الشحن اللي دفعته لشركة، وبعدها المحفظة بتظهر هنا.',
    avail: (a, r) => `المتاح ${a} · المحجوز ${r}`,
    settlements: 'التسويات', settlementsFail: 'ماقدرناش نحمّل التسويات', noSettle: 'مفيش تسويات لسه', noSettleBody: 'الشركة بتسوّي مبيعاتك كل فترة. كل تسوية بتوضّح عليك كام أو ليك كام.',
    line: (g, c, net) => `المبيعات ${g} · العمولة ${c} · ${net}`, owe: (v) => `عليك ${v}`, owed: (v) => `ليك ${v}`, ref: 'مرجع',
  },
  sell: {
    title: 'بيع رحلة', loadFail: 'ماقدرناش نحمّل الرحلات', none: 'مفيش رحلات للبيع', noneBody: 'الرحلات بتظهر هنا لما اتفاقية الشركة تبقى نشطة والشركة تجدول رحلات على الخطوط المتفق عليها.',
    branchFirst: 'ضيف فرع الأول', branchFirstBody: 'كل بيعة بتتسجّل على فرع من فروعك.', trip: 'الرحلة', branch: 'الفرع', name: 'اسم العميل', phone: 'تليفون العميل', seats: 'عدد الكراسي', payment: 'الدفع',
    cashOpt: 'كاش، بيتحصّل في الفرع', prepaidOpt: 'محفظة مدفوعة مقدّم', send: 'ابعت للشركة', free: (n) => `${n} فاضي`,
  },
  tickets: {
    show: 'إظهار التذاكر', showNew: 'إظهار تذاكر جديدة', unavailable: 'التذاكر مش متاحة للبيعة دي.', replaced: 'لما تظهر التذاكر تاني، أكواد QR القديمة بتبطّل تشتغل.',
    ticket: (i) => `تذكرة ${i}`, boarded: ' · ركب',
  },
  reports: { title: 'التقارير' },
};

export const AGENT_TEXT: Record<Lang, AgentText> = { en, ar };
