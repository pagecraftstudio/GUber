'use client';
import { useState, useTransition } from 'react';
import { DataTable, type Column } from '@/ds/data/DataTable';
import { formatMoney } from '@/ds/format';
import { useDsLang } from '@/ds/lang';
import { Button } from '@/ds/primitives/Button';
import { PageHeaderMasar } from '@/features/dashboard/masar/PageHeaderMasar';
import { setShipmentStatusAction } from './shipments';
import type { ShipmentRow } from './shipments-data';

const TEXT = {
  en: { title: 'Bag-only requests', text: 'Bags sent without a passenger. Confirm or reject each request.', ref: 'Reference', trip: 'Trip', bags: 'Bags', sender: 'Sender', receiver: 'Receiver', stops: 'Pickup to drop-off', total: 'Total', status: 'Status', actions: 'Actions', empty: 'No bag-only requests yet', emptyText: 'Requests appear here when a customer asks to send bags on one of your trips.', failed: 'Could not update the request. Refresh and try again.',
    confirmed: 'Confirm', rejected: 'Reject', delivered: 'Mark delivered', cancelled: 'Cancel', s: { pending: 'Pending', confirmed: 'Confirmed', rejected: 'Rejected', cancelled: 'Cancelled', delivered: 'Delivered' } },
  ar: { title: 'طلبات نقل الشنط', text: 'شنط بتتبعت من غير راكب. أكّد أو ارفض كل طلب.', ref: 'المرجع', trip: 'الرحلة', bags: 'الشنط', sender: 'المرسل', receiver: 'المستلم', stops: 'من نقطة الاستلام للتسليم', total: 'الإجمالي', status: 'الحالة', actions: 'الإجراءات', empty: 'مفيش طلبات نقل شنط لسه', emptyText: 'الطلبات بتظهر هنا لما عميل يطلب يبعت شنط على إحدى رحلاتك.', failed: 'ماقدرناش نحدّث الطلب. حدّث الصفحة وجرّب تاني.',
    confirmed: 'تأكيد', rejected: 'رفض', delivered: 'تم التسليم', cancelled: 'إلغاء', s: { pending: 'قيد المراجعة', confirmed: 'مؤكد', rejected: 'مرفوض', cancelled: 'ملغي', delivered: 'تم التسليم' } },
} as const;
const NEXT: Record<string, readonly ('confirmed' | 'rejected' | 'delivered' | 'cancelled')[]> = { pending: ['confirmed', 'rejected'], confirmed: ['delivered', 'cancelled'] };

export function ShipmentsView({ rows, canWrite }: { rows: ShipmentRow[]; canWrite: boolean }) {
  const lang = useDsLang();
  const t = TEXT[lang];
  const [pending, start] = useTransition();
  const [failed, setFailed] = useState(false);
  const act = (id: string, status: 'confirmed' | 'rejected' | 'delivered' | 'cancelled') => start(async () => { setFailed(!(await setShipmentStatusAction({ id, status })).ok); });
  const cols: Column<ShipmentRow>[] = [
    { key: 'ref', primary: true, header: t.ref, cell: (r) => r.reference },
    { key: 'trip', header: t.trip, cell: (r) => [r.routeName, r.departureAt ? new Date(r.departureAt).toLocaleString(lang === 'ar' ? 'ar-EG' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short' }) : null].filter(Boolean).join(' · ') },
    { key: 'bags', header: t.bags, cell: (r) => r.bagsCount },
    { key: 'sender', header: t.sender, cell: (r) => <span>{r.senderName}<span dir="ltr" className="block text-ink-muted">{r.senderPhone}</span></span> },
    { key: 'receiver', header: t.receiver, cell: (r) => <span>{r.receiverName}<span dir="ltr" className="block text-ink-muted">{r.receiverPhone}</span></span> },
    { key: 'stops', header: t.stops, cell: (r) => `${r.pickup ?? '-'} → ${r.dropoff ?? '-'}` },
    { key: 'total', header: t.total, cell: (r) => formatMoney(r.total, r.currency, lang) },
    { key: 'status', header: t.status, cell: (r) => t.s[r.status as keyof typeof t.s] ?? r.status },
    ...(canWrite ? [{ key: 'actions', header: t.actions, cell: (r: ShipmentRow) => (
      <div className="flex flex-wrap gap-2">{(NEXT[r.status] ?? []).map((s) => <Button key={s} variant={s === 'confirmed' || s === 'delivered' ? 'primary' : 'secondary'} disabled={pending} onClick={() => act(r.id, s)}>{t[s]}</Button>)}</div>) }] : []),
  ];
  return (
    <>
      <PageHeaderMasar title={t.title} description={t.text} />
      {failed ? <p role="alert" className="mb-4 text-sm text-status-error-fg">{t.failed}</p> : null}
      <DataTable caption={t.title} columns={cols} rows={rows} rowId={(r) => r.id} empty={{ title: t.empty, description: t.emptyText }} />
    </>
  );
}
