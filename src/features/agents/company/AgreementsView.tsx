'use client';
import { useState, useTransition } from 'react';
import { useDsLang } from '@/ds/lang';
import { Button } from '@/ds/primitives/Button';
import { AgentsTabs } from './AgentsTabs';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { agreementAction } from './actions';
import type { AgreementRow, RouteOption } from './data';

const TEXT = {
  en: { title: 'Sales agents', text: 'Agents MALAKY proposes to sell your trips. Accept, set your commission inside the allowed range, and choose the routes they may sell.',
    empty: 'No agent proposals yet', emptyText: 'When MALAKY proposes a sales agent for your company, it appears here.', failed: 'Could not save. Refresh and try again.', saved: 'Saved.',
    rate: 'Commission %', range: 'Allowed', modes: 'Payment', cycle: 'Settlement', routes: 'Routes the agent may sell', noRoutes: 'You have no routes yet.',
    accept: 'Accept', decline: 'Decline', saveRate: 'Save rate', saveRoutes: 'Save routes', suspend: 'Suspend', resume: 'Resume', end: 'End agreement',
    s: { proposed: 'Proposed', active: 'Active', suspended: 'Suspended', terminated: 'Ended', declined: 'Declined' }, m: { cash: 'Cash', prepaid: 'Prepaid wallet' }, c: { weekly: 'Weekly', biweekly: 'Every two weeks', monthly: 'Monthly' } },
  ar: { title: 'وكلاء البيع', text: 'الوكلاء اللي مالاكي بتقترحهم لبيع رحلاتك. اقبل، وحدد العمولة في النطاق المسموح، واختار المسارات اللي يقدر يبيعها.',
    empty: 'مفيش اقتراحات وكلاء لسه', emptyText: 'لما مالاكي تقترح وكيل بيع لشركتك هيظهر هنا.', failed: 'ماقدرناش نحفظ. حدّث الصفحة وجرّب تاني.', saved: 'تم الحفظ.',
    rate: 'العمولة ٪', range: 'المسموح', modes: 'الدفع', cycle: 'التسوية', routes: 'المسارات اللي يقدر الوكيل يبيعها', noRoutes: 'مفيش مسارات عندك لسه.',
    accept: 'قبول', decline: 'رفض', saveRate: 'حفظ العمولة', saveRoutes: 'حفظ المسارات', suspend: 'إيقاف', resume: 'استئناف', end: 'إنهاء الاتفاق',
    s: { proposed: 'مقترح', active: 'نشط', suspended: 'موقوف', terminated: 'منتهي', declined: 'مرفوض' }, m: { cash: 'كاش', prepaid: 'محفظة مدفوعة مسبقًا' }, c: { weekly: 'أسبوعي', biweekly: 'كل أسبوعين', monthly: 'شهري' } },
} as const;
const pct = (n: number) => `${+(n * 100).toFixed(2)}%`;

function Card({ a, routes, canWrite }: { a: AgreementRow; routes: RouteOption[]; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  const [pending, start] = useTransition();
  const [msg, setMsg] = useState<'saved' | 'failed' | null>(null);
  const [rate, setRate] = useState(String(+(a.rate * 100).toFixed(2)));
  const [picked, setPicked] = useState(() => new Set(a.routeIds));
  const run = (p: Parameters<typeof agreementAction>[0]) => start(async () => { setMsg((await agreementAction(p)).ok ? 'saved' : 'failed'); });
  const r = Number(rate) / 100;
  const open = a.status === 'proposed' || a.status === 'active' || a.status === 'suspended';
  return (
    <li className="space-y-3 rounded-ds-md border border-line-default bg-surface-card p-4">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <p className="text-base font-medium text-ink-primary"><bdi>{a.agentName}</bdi>{a.agentPhone ? <span dir="ltr" className="ms-2 text-sm font-normal text-ink-muted">{a.agentPhone}</span> : null}</p>
        <span className="rounded-ds-sm border border-line-default px-1.5 py-0.5 text-[12px] text-ink-secondary">{t.s[a.status as keyof typeof t.s] ?? a.status}</span>
      </div>
      <p className="text-sm text-ink-secondary tabular-nums">
        {t.rate}: {pct(a.rate)} · {t.range}: {pct(a.min)}–{pct(a.max)} · {t.modes}: {a.modes.map((m) => t.m[m as keyof typeof t.m] ?? m).join(', ')} · {t.cycle}: {t.c[a.cycle as keyof typeof t.c] ?? a.cycle}
      </p>
      {canWrite && open ? (
        <div className="space-y-3">
          {a.status !== 'proposed' ? null : (
            <div className="flex flex-wrap gap-2">
              <Button disabled={pending} onClick={() => run({ op: 'respond', id: a.id, accept: true, rate: r })}>{t.accept}</Button>
              <Button variant="secondary" disabled={pending} onClick={() => run({ op: 'respond', id: a.id, accept: false })}>{t.decline}</Button>
            </div>
          )}
          <div className="flex flex-wrap items-end gap-2">
            <label className="text-sm text-ink-secondary">{t.rate}
              <input type="number" inputMode="decimal" dir="ltr" step="0.01" min={a.min * 100} max={a.max * 100} value={rate} onChange={(e) => setRate(e.target.value)}
                className="mt-1 block w-28 rounded-ds-md border border-line-default bg-surface-card px-2 py-1.5 text-ink-primary" />
            </label>
            {a.status === 'proposed' ? null : <Button variant="secondary" disabled={pending} onClick={() => run({ op: 'rate', id: a.id, rate: r })}>{t.saveRate}</Button>}
          </div>
          <fieldset className="space-y-1">
            <legend className="text-sm text-ink-secondary">{t.routes}</legend>
            {routes.length === 0 ? <p className="text-sm text-ink-muted">{t.noRoutes}</p> : routes.map((x) => (
              <label key={x.id} className="flex items-center gap-2 text-sm text-ink-primary">
                <input type="checkbox" checked={picked.has(x.id)} onChange={() => setPicked((s) => { const n = new Set(s); if (n.has(x.id)) n.delete(x.id); else n.add(x.id); return n; })} />
                <bdi>{x.name}</bdi>
              </label>
            ))}
            {a.status === 'proposed' ? null : <Button variant="secondary" disabled={pending} onClick={() => run({ op: 'routes', id: a.id, routeIds: [...picked] })}>{t.saveRoutes}</Button>}
          </fieldset>
          {a.status === 'proposed' ? null : (
            <div className="flex flex-wrap gap-2">
              {a.status === 'active' ? <Button variant="secondary" disabled={pending} onClick={() => run({ op: 'status', id: a.id, status: 'suspended' })}>{t.suspend}</Button> : null}
              {a.status === 'suspended' ? <Button variant="secondary" disabled={pending} onClick={() => run({ op: 'status', id: a.id, status: 'active' })}>{t.resume}</Button> : null}
              <Button variant="secondary" disabled={pending} onClick={() => run({ op: 'status', id: a.id, status: 'terminated' })}>{t.end}</Button>
            </div>
          )}
          {msg ? <p role={msg === 'failed' ? 'alert' : 'status'} className={msg === 'failed' ? 'text-sm text-status-error-fg' : 'text-sm text-ink-secondary'}>{msg === 'failed' ? t.failed : t.saved}</p> : null}
        </div>
      ) : null}
    </li>
  );
}

export function AgreementsView({ agreements, routes, canWrite }: { agreements: AgreementRow[]; routes: RouteOption[]; canWrite: boolean }) {
  const t = TEXT[useDsLang()];
  return (
    <>
      <AgentsTabs />
      <PageHeaderMasar title={t.title} description={t.text} />
      {agreements.length === 0 ? (
        <div className="rounded-ds-md border border-line-default bg-surface-card p-6"><p className="font-medium text-ink-primary">{t.empty}</p><p className="mt-1 text-sm text-ink-secondary">{t.emptyText}</p></div>
      ) : <ul className="space-y-3">{agreements.map((a) => <Card key={a.id} a={a} routes={routes} canWrite={canWrite} />)}</ul>}
    </>
  );
}
