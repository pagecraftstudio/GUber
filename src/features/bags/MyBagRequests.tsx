'use client';
import { useEffect, useState, useTransition } from 'react';
import { Button } from '@/ds/primitives/Button';
import { preferredLocale } from '@/lib/locale/preferred';
import { cancelMyBagShipmentAction } from './my-bags';

export type MyBagRow = { id: string; company_name: string; reference: string; origin_name: string; destination_name: string; departure_at: string; bags_count: number; total_amount: number; currency: string; status: string; receiver_name: string; pickup_name: string; dropoff_name: string };

const STATUS = {
  en: { pending: 'Waiting for the company', confirmed: 'Confirmed', rejected: 'Rejected', cancelled: 'Cancelled', delivered: 'Delivered' },
  ar: { pending: 'في انتظار الشركة', confirmed: 'متأكد', rejected: 'مرفوض', cancelled: 'ملغي', delivered: 'اتسلّم' },
} as const;

export function MyBagRequests({ rows }: { rows: MyBagRow[] }) {
  // Standalone page (no LocaleProvider): read the saved choice after mount, English until then.
  const [lang, setLang] = useState<'ar' | 'en'>('en');
  useEffect(() => { setLang(preferredLocale() ?? 'en'); }, []);
  const ar = lang === 'ar';
  const [pending, start] = useTransition();
  const [failed, setFailed] = useState(false);
  const st = STATUS[lang] as Record<string, string>;
  const fmt = (n: number, c: string) => new Intl.NumberFormat(ar ? 'ar-EG' : 'en-EG', { style: 'currency', currency: c }).format(n);
  const when = (d: string) => new Intl.DateTimeFormat(ar ? 'ar-EG' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Africa/Cairo' }).format(new Date(d));
  return (
    <main dir={ar ? 'rtl' : 'ltr'} className="mx-auto flex w-full max-w-2xl flex-col gap-4 px-4 py-8">
      <h1 className="text-xl font-medium">{ar ? 'طلبات الشنط بتاعتي' : 'My bag requests'}</h1>
      {failed ? <p role="alert" className="text-sm text-status-error-fg">{ar ? 'ماقدرناش نلغي الطلب. جرّب تاني.' : 'Could not cancel the request. Try again.'}</p> : null}
      {rows.length === 0 ? <p className="text-sm text-ink-secondary">{ar ? 'مفيش طلبات شنط لسه.' : 'No bag requests yet.'}</p> : (
        <ul className="flex flex-col gap-3">
          {rows.map((r) => (
            <li key={r.id} className="flex flex-col gap-2 rounded-xl border border-line-default p-4 text-sm">
              <div className="flex justify-between gap-3"><span className="font-medium">{r.origin_name} → {r.destination_name}</span><span className="text-ink-secondary">{st[r.status] ?? r.status}</span></div>
              <p className="text-ink-secondary">{r.company_name} · {when(r.departure_at)}</p>
              <p>{r.bags_count} {ar ? 'شنطة' : r.bags_count === 1 ? 'bag' : 'bags'} · {fmt(r.total_amount, r.currency)}</p>
              <p className="text-ink-secondary">{r.pickup_name} → {r.dropoff_name} · {ar ? 'المستلم' : 'Receiver'}: {r.receiver_name}</p>
              <p dir="ltr" className="text-ink-muted">{r.reference}</p>
              {r.status === 'pending' ? (
                <div><Button variant="secondary" loading={pending} onClick={() => start(async () => { const x = await cancelMyBagShipmentAction(r.id); setFailed(!x.ok); })}>{ar ? 'إلغاء الطلب' : 'Cancel request'}</Button></div>
              ) : null}
            </li>
          ))}
        </ul>
      )}
    </main>
  );
}
