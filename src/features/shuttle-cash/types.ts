/** Cash side of the shuttle (migration 0088). Mappers use safe defaults: a missing field never crashes a screen. */
type Json = Record<string, unknown>;
const obj = (v: unknown): Json => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Json) : {});
const arr = (v: unknown): Json[] => (Array.isArray(v) ? v.map(obj) : []);
const str = (v: unknown): string => (typeof v === 'string' ? v : '');
const strOrNull = (v: unknown): string | null => (typeof v === 'string' ? v : null);
const num = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) ? v : Number.isFinite(Number(v)) && v !== null && v !== '' ? Number(v) : 0);

export const PAYMENT_METHODS = ['cash', 'vodafone_cash', 'instapay'] as const;
export type PaymentMethod = (typeof PAYMENT_METHODS)[number];

/** Business answers of collect / void. An outcome this build does not know becomes `unknown` (generic refusal on screen). */
export const PAYMENT_OUTCOMES = ['collected', 'already_paid', 'over_collection', 'pass_booking', 'not_boarded', 'method_unavailable', 'voided', 'already_voided', 'not_reconciled', 'no_open_day'] as const;
export type PaymentOutcome = (typeof PAYMENT_OUTCOMES)[number] | 'unknown';
export type PaymentAnswer = {
  outcome: PaymentOutcome; paymentId: string | null; amount: number | null; method: PaymentMethod | null;
  due: number; collected: number; balance: number; status: string | null; replayed: boolean;
};
export const toPaymentAnswer = (raw: unknown): PaymentAnswer => {
  const r = obj(raw); const o = str(r.outcome); const m = str(r.method);
  return {
    outcome: (PAYMENT_OUTCOMES as readonly string[]).includes(o) ? (o as PaymentOutcome) : 'unknown',
    paymentId: strOrNull(r.payment_id) ?? strOrNull(r.void_id), amount: r.amount == null ? null : num(r.amount),
    method: (PAYMENT_METHODS as readonly string[]).includes(m) ? (m as PaymentMethod) : null,
    due: num(r.due), collected: num(r.collected), balance: num(r.balance), status: strOrNull(r.status), replayed: r.replayed === true,
  };
};

export type UnpaidRow = { bookingId: string; passenger: string | null; seats: number; runNo: number; fromName: string; toName: string; due: number; collected: number; balance: number };
export type CollectorTotal = { userId: string | null; name: string | null; role: string | null; collected: number };
export type Unpaid = {
  serviceDate: string; day: { id: string; status: string } | null;
  totals: { due: number; collected: number; outstanding: number; passBookings: number } | null;
  byCollector: CollectorTotal[]; unpaid: UnpaidRow[];
};
export const toUnpaid = (raw: unknown): Unpaid => {
  const r = obj(raw); const d = r.day && typeof r.day === 'object' ? obj(r.day) : null; const t = r.totals && typeof r.totals === 'object' ? obj(r.totals) : null;
  return {
    serviceDate: str(r.service_date), day: d ? { id: str(d.id), status: str(d.status) } : null,
    totals: t ? { due: num(t.due), collected: num(t.collected), outstanding: num(t.outstanding), passBookings: num(t.pass_bookings) } : null,
    byCollector: arr(r.by_collector).map((c) => ({ userId: strOrNull(c.user_id), name: strOrNull(c.name), role: strOrNull(c.role), collected: num(c.collected) })),
    unpaid: arr(r.unpaid).map((u) => ({
      bookingId: str(u.booking_id), passenger: strOrNull(u.passenger), seats: num(u.seats), runNo: num(u.run_no), fromName: str(u.from_name), toName: str(u.to_name),
      due: num(u.due), collected: num(u.collected), balance: num(u.balance),
    })),
  };
};

export type DriverCashRow = { bookingId: string; passenger: string | null; seats: number; status: 'boarded' | 'completed'; toName: string; due: number; collected: number; balance: number; dueNow: boolean };
export type DriverCash = { sessionId: string; runNo: number | null; rows: DriverCashRow[] };
export const toDriverCash = (raw: unknown): DriverCash => {
  const r = obj(raw);
  return {
    sessionId: str(r.session_id), runNo: r.run_no == null ? null : num(r.run_no),
    rows: arr(r.rows).filter((x) => str(x.booking_id) !== '').map((x) => ({
      bookingId: str(x.booking_id), passenger: strOrNull(x.passenger), seats: num(x.seats), status: x.status === 'completed' ? 'completed' : 'boarded',
      toName: str(x.to_name), due: num(x.due), collected: num(x.collected), balance: num(x.balance), dueNow: x.due_now === true,
    })),
  };
};

/** One ledger row, read straight from shuttle_payments (RLS: shuttle.cash). Needed so a manager can pick the entry to void. */
export type PaymentRow = {
  id: string; bookingId: string; kind: 'collect' | 'void'; amount: number; method: PaymentMethod; collectedAt: string; role: string | null;
  voidsPaymentId: string | null; reason: string | null; override: boolean;
};
export type PaymentDbRow = {
  id: string; booking_id: string; kind: 'collect' | 'void'; amount: number | string; method: PaymentMethod; collected_at: string; collected_role: string | null;
  voids_payment_id: string | null; reason: string | null; override: boolean;
};
export const PAYMENT_SELECT = 'id, booking_id, kind, amount, method, collected_at, collected_role, voids_payment_id, reason, override';
export const toPaymentRow = (r: PaymentDbRow): PaymentRow => ({
  id: r.id, bookingId: r.booking_id, kind: r.kind, amount: Number(r.amount), method: r.method, collectedAt: r.collected_at, role: r.collected_role,
  voidsPaymentId: r.voids_payment_id, reason: r.reason, override: r.override,
});
