/** Close and reconcile a shuttle day (migration 0093). Mappers use safe defaults: a missing field never crashes a screen. */
type Json = Record<string, unknown>;
const obj = (v: unknown): Json => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Json) : {});
const arr = (v: unknown): Json[] => (Array.isArray(v) ? v.map(obj) : []);
const str = (v: unknown): string => (typeof v === 'string' ? v : '');
const strOrNull = (v: unknown): string | null => (typeof v === 'string' ? v : null);
const num = (v: unknown): number => (v !== null && v !== '' && Number.isFinite(Number(v)) ? Number(v) : 0);

export const METHODS = ['cash', 'vodafone_cash', 'instapay'] as const;
export type Method = (typeof METHODS)[number];
const method = (v: unknown): Method => ((METHODS as readonly string[]).includes(str(v)) ? (str(v) as Method) : 'cash');

export type Blockers = { sessionsLive: number; legsInTransit: number; aboard: number; liveSessions: { sessionId: string; plate: string; state: string }[] };
export type Totals = { due: number; collected: number; outstanding: number; passBookings: number; unpaidBookings: number };
export type ExpectedLine = { collectorId: string | null; name: string | null; role: string | null; method: Method; expected: number };
export type ReconLine = ExpectedLine & { declared: number; difference: number };
export type Reconciliation = { id: string; reconciledAt: string; reconciledBy: string | null; note: string | null; totals: Totals; lines: ReconLine[] };
export type DayLedger = {
  day: { id: string; status: string; serviceDate: string; closedAt: string | null };
  blockers: Blockers | null;
  /** null when the viewer lacks shuttle.cash */
  cash: { totals: Totals; expected: ExpectedLine[]; reconciliation: Reconciliation | null } | null;
};

const toTotals = (v: unknown): Totals => { const t = obj(v); return { due: num(t.due), collected: num(t.collected), outstanding: num(t.outstanding), passBookings: num(t.pass_bookings), unpaidBookings: num(t.unpaid_bookings) }; };
const toLine = (l: Json): ExpectedLine => ({ collectorId: strOrNull(l.collector_id), name: strOrNull(l.name), role: strOrNull(l.role), method: method(l.method), expected: num(l.expected) });
const toRecon = (v: unknown): Reconciliation => {
  const r = obj(v);
  return { id: str(r.reconciliation_id), reconciledAt: str(r.reconciled_at), reconciledBy: strOrNull(r.reconciled_by_name), note: strOrNull(r.note), totals: toTotals(r.totals),
    lines: arr(r.lines).map((l) => ({ ...toLine(l), declared: num(l.declared), difference: num(l.difference) })) };
};

export const toDayLedger = (raw: unknown): DayLedger => {
  const r = obj(raw); const d = obj(r.day); const b = r.blockers ? obj(r.blockers) : null; const c = r.cash ? obj(r.cash) : null;
  return {
    day: { id: str(d.id), status: str(d.status), serviceDate: str(d.service_date), closedAt: strOrNull(d.closed_at) },
    blockers: b ? { sessionsLive: num(b.sessions_live), legsInTransit: num(b.legs_in_transit), aboard: num(b.aboard),
      liveSessions: arr(b.live_sessions).map((s) => ({ sessionId: str(s.session_id), plate: str(s.plate), state: str(s.state) })) } : null,
    cash: c ? { totals: toTotals(c.totals), expected: arr(c.expected).map(toLine), reconciliation: c.reconciliation ? toRecon(c.reconciliation) : null } : null,
  };
};

export const CLOSE_OUTCOMES = ['closed', 'already_closed', 'blocked', 'not_open'] as const;
export type CloseAnswer = { outcome: (typeof CLOSE_OUTCOMES)[number] | 'unknown'; blockers: Blockers | null };
export const toCloseAnswer = (raw: unknown): CloseAnswer => {
  const r = obj(raw); const o = str(r.outcome); const l = toDayLedger({ blockers: r.blockers, day: {} });
  return { outcome: (CLOSE_OUTCOMES as readonly string[]).includes(o) ? (o as CloseAnswer['outcome']) : 'unknown', blockers: l.blockers };
};

export const RECONCILE_OUTCOMES = ['reconciled', 'already_reconciled', 'not_closed', 'declaration_mismatch', 'note_required'] as const;
export type ReconcileAnswer = { outcome: (typeof RECONCILE_OUTCOMES)[number] | 'unknown'; reconciliation: Reconciliation | null; missing: ExpectedLine[]; unknown: number };
export const toReconcileAnswer = (raw: unknown): ReconcileAnswer => {
  const r = obj(raw); const o = str(r.outcome); const known = (RECONCILE_OUTCOMES as readonly string[]).includes(o);
  return { outcome: known ? (o as ReconcileAnswer['outcome']) : 'unknown', reconciliation: o === 'reconciled' || o === 'already_reconciled' ? toRecon(r) : null,
    missing: arr(r.missing).map(toLine), unknown: arr(r.unknown).length };
};

/** Needs-attention counts of one day (RLS-filtered selects). */
export type Attention = { halted: number; overdueLegs: number; requestsWaiting: number };
