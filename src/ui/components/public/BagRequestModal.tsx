import React, { useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import { Modal } from '@/ds/feedback/Dialog';
import { Button } from '@/ds/primitives/Button';
import { Field } from '@/ds/primitives/Field';
import { Input, Select, Textarea } from '@/ds/primitives/Input';
import { formatMoney } from '@/ds/format';
import { useCaptchaGate } from '@/components/captcha/useCaptchaGate';
import { obtainCaptchaPassAction } from '@/features/captcha/actions';
import { errorText } from '@/features/my-subscriptions/ui/text';
import { useLocale } from '../../context/LocaleContext';
import { useAuth } from '../../context/AuthContext';
import { transportService } from '../../lib/transportService';
import { describeBackendError } from '../../lib/real/customerBackend';

const TEXT = {
  en: { title: 'Send bags only', sub: 'Your bags travel on this trip without a seat. The company confirms the request.', bags: 'Number of bags', sender: 'Sender name', senderPhone: 'Sender phone', receiver: 'Receiver name', receiverPhone: 'Receiver phone', pickup: 'Pickup stop', dropoff: 'Drop-off stop', notes: 'Notes (optional)', choose: 'Choose a stop', price: 'Price', send: 'Send request', cancel: 'Close', phoneHint: 'Egyptian mobile, like 01012345678', needed: 'Fill in every required field.', phoneBad: 'Enter a valid Egyptian mobile number.', order: 'Pickup must come before drop-off.', done: 'Request sent', doneText: 'The company will confirm it. You can follow or cancel it while it is pending.', view: 'My bag requests', ref: 'Reference', signIn: 'Sign in to send bags.' },
  ar: { title: 'إرسال شنط فقط', sub: 'شنطك هتسافر على الرحلة دي من غير مقعد. الشركة بتأكد الطلب.', bags: 'عدد الشنط', sender: 'اسم المرسل', senderPhone: 'موبايل المرسل', receiver: 'اسم المستلم', receiverPhone: 'موبايل المستلم', pickup: 'نقطة الاستلام', dropoff: 'نقطة التسليم', notes: 'ملاحظات (اختياري)', choose: 'اختار نقطة', price: 'السعر', send: 'ابعت الطلب', cancel: 'إغلاق', phoneHint: 'موبايل مصري زي 01012345678', needed: 'املأ كل الخانات المطلوبة.', phoneBad: 'اكتب رقم موبايل مصري صحيح.', order: 'نقطة الاستلام لازم تيجي قبل التسليم.', done: 'الطلب اتبعت', doneText: 'الشركة هتأكده. تقدر تتابعه أو تلغيه طول ما هو قيد المراجعة.', view: 'طلبات الشنط بتاعتي', ref: 'المرجع', signIn: 'سجّل دخولك علشان تبعت شنط.' },
} as const;
const PHONE = /^01[0125][0-9]{8}$/;
type Stop = { id: string; name: string; order: number; type: 'pickup' | 'dropoff' | 'both' };

export function BagRequestModal({ open, onClose, tripId, routeTitle, pricePerBag, bagsLeft }: { open: boolean; onClose: () => void; tripId: string; routeTitle: string; pricePerBag: number; bagsLeft: number }) {
  const { locale } = useLocale();
  const lang = locale === 'ar' ? 'ar' : 'en';
  const t = TEXT[lang];
  const { user, profile, isAuthenticated, openAuthModal } = useAuth();
  const gate = useCaptchaGate('booking', lang);
  const key = useRef(crypto.randomUUID());
  const [stops, setStops] = useState<Stop[]>([]);
  const [f, setF] = useState({ bags: 1, sender: '', senderPhone: '', receiver: '', receiverPhone: '', pickup: '', dropoff: '', notes: '' });
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const [done, setDone] = useState<{ reference: string } | null>(null);
  const set = (k: keyof typeof f, v: string | number) => setF((p) => ({ ...p, [k]: v }));

  useEffect(() => {
    if (!open) return;
    setDone(null); setError(''); key.current = crypto.randomUUID();
    setF((p) => ({ ...p, sender: profile?.fullName || user?.fullName || p.sender, senderPhone: profile?.phone || user?.phone || p.senderPhone }));
    let on = true;
    transportService.getTripStopOptions(tripId).then((s) => { if (on) setStops(s); }).catch(() => { if (on) setError(t.needed); });
    return () => { on = false; };
  }, [open, tripId]); // eslint-disable-line react-hooks/exhaustive-deps

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!isAuthenticated) { openAuthModal('login'); return; }
    const sp = f.senderPhone.replace(/\s+/g, ''); const rp = f.receiverPhone.replace(/\s+/g, '');
    if (!f.sender.trim() || !f.receiver.trim() || !f.pickup || !f.dropoff) { setError(t.needed); return; }
    if (!PHONE.test(sp) || !PHONE.test(rp)) { setError(t.phoneBad); return; }
    const a = stops.find((s) => s.id === f.pickup); const b = stops.find((s) => s.id === f.dropoff);
    if (!a || !b || a.order >= b.order) { setError(t.order); return; }
    setError(''); setLoading(true);
    try {
      const pass = await obtainCaptchaPassAction('booking', gate.token);
      gate.spent();
      if (!pass.ok) { setError(errorText(lang, pass.code, pass.detail)); return; }
      const r = await transportService.createBagRequest({ tripId, bags: f.bags, senderName: f.sender, senderPhone: sp, receiverName: f.receiver, receiverPhone: rp, pickupStopId: f.pickup, dropoffStopId: f.dropoff, idempotencyKey: key.current, notes: f.notes.trim() });
      setDone({ reference: r.reference });
    } catch (err) {
      key.current = crypto.randomUUID();
      setError(describeBackendError(err, locale));
    } finally { setLoading(false); }
  };

  const money = (n: number) => formatMoney(n, 'EGP', lang);
  const maxBags = Math.min(bagsLeft, 20);
  return (
    <Modal open={open} onClose={onClose} size="lg" title={t.title} subtitle={`${routeTitle} · ${t.sub}`}
      footer={done ? <Button onClick={onClose}>{t.cancel}</Button> : <>
        <Button variant="secondary" onClick={onClose}>{t.cancel}</Button>
        <Button type="submit" form="bag-request" loading={loading} disabled={gate.enforced !== false && !gate.ready}>{isAuthenticated ? t.send : t.signIn}</Button>
      </>}>
      {done ? (
        <div className="flex flex-col gap-3" role="status">
          <h3 className="text-base font-medium">{t.done}</h3>
          <p className="text-sm text-ink-secondary">{t.doneText}</p>
          <p className="text-sm">{t.ref}: <span dir="ltr" className="font-medium">{done.reference}</span></p>
          <Link href="/my-bookings/bags" className="text-sm font-medium text-action underline underline-offset-4">{t.view}</Link>
        </div>
      ) : (
        <form id="bag-request" onSubmit={submit} noValidate className="flex flex-col gap-4">
          <Field label={t.bags}>
            <Select value={f.bags} onChange={(e) => set('bags', Number(e.target.value))}>{Array.from({ length: maxBags }, (_, i) => i + 1).map((n) => <option key={n} value={n}>{n}</option>)}</Select>
          </Field>
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label={t.sender} required><Input value={f.sender} onChange={(e) => set('sender', e.target.value)} autoComplete="name" /></Field>
            <Field label={t.senderPhone} hint={t.phoneHint} required><Input dir="ltr" inputMode="tel" value={f.senderPhone} onChange={(e) => set('senderPhone', e.target.value)} autoComplete="tel" /></Field>
            <Field label={t.receiver} required><Input value={f.receiver} onChange={(e) => set('receiver', e.target.value)} /></Field>
            <Field label={t.receiverPhone} hint={t.phoneHint} required><Input dir="ltr" inputMode="tel" value={f.receiverPhone} onChange={(e) => set('receiverPhone', e.target.value)} /></Field>
            <Field label={t.pickup} required>
              <Select value={f.pickup} onChange={(e) => set('pickup', e.target.value)}><option value="">{t.choose}</option>{stops.filter((s) => s.type !== 'dropoff').map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}</Select>
            </Field>
            <Field label={t.dropoff} required>
              <Select value={f.dropoff} onChange={(e) => set('dropoff', e.target.value)}><option value="">{t.choose}</option>{stops.filter((s) => s.type !== 'pickup').map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}</Select>
            </Field>
          </div>
          <Field label={t.notes}><Textarea rows={2} maxLength={1000} value={f.notes} onChange={(e) => set('notes', e.target.value)} /></Field>
          <p className="flex justify-between border-t border-line-default pt-3 text-base font-medium"><span>{t.price} ({f.bags} × {money(pricePerBag)})</span><span className="tabular-nums">{money(pricePerBag * f.bags)}</span></p>
          {gate.widget}
          {error ? <p role="alert" className="text-sm text-status-error-fg">{error}</p> : null}
        </form>
      )}
    </Modal>
  );
}
