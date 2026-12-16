'use client';
import { useId, useState } from 'react';
import { FormField } from '@/components/dashboard/FormParts';
import { useDashLang } from '@/features/dashboard/lang';
import type { BagSettings } from './schema';

const TEXT = {
  en: { title: 'Bags', hint: 'How many bags the trip can carry. Zero means passengers cannot bring bags.', capacity: 'Bag capacity per trip', perPassenger: 'Bags per passenger', bagOnly: 'Accept bag-only transport (bags without a passenger)', price: 'Price per bag (EGP)', priceHint: 'Required when bag-only is on.' },
  ar: { title: 'الشنط', hint: 'عدد الشنط اللي الرحلة تستحمله. صفر يعني الركاب مايقدروش ياخدوا شنط.', capacity: 'سعة الشنط في الرحلة', perPassenger: 'عدد الشنط للراكب', bagOnly: 'قبول نقل الشنط بدون راكب', price: 'سعر الشنطة (جنيه)', priceHint: 'مطلوب لو نقل الشنط مفعّل.' },
} as const;

/** Bag settings inputs shared by the route form (defaults for new trips) and the trip dialog. Names match bagFieldsFromForm. */
export function BagSettingsFields({ value, readOnly = false }: { value: BagSettings; readOnly?: boolean }) {
  const T = TEXT[useDashLang()];
  const id = useId();
  const [bagOnly, setBagOnly] = useState(value.bagOnlyEnabled);
  return (
    <fieldset disabled={readOnly} className="space-y-3 rounded-2xl border border-line-default bg-surface-card p-4">
      <legend className="px-1 text-sm font-bold">{T.title}</legend>
      <p className="text-xs text-ink-secondary">{T.hint}</p>
      <div className="grid gap-3 sm:grid-cols-2">
        <FormField name="bagCapacity" label={T.capacity} type="number" min={0} max={500} step="1" inputMode="numeric" defaultValue={String(value.bagCapacity)} required />
        <FormField name="maxBagsPerPassenger" label={T.perPassenger} type="number" min={0} max={20} step="1" inputMode="numeric" defaultValue={String(value.maxBagsPerPassenger)} required />
      </div>
      <label htmlFor={`${id}-b`} className="flex items-start gap-2.5 text-sm font-semibold">
        <input id={`${id}-b`} type="checkbox" checked={bagOnly} onChange={(e) => setBagOnly(e.target.checked)} className="mt-0.5 h-4 w-4 accent-action" />
        <span>{T.bagOnly}</span>
      </label>
      <input type="hidden" name="bagOnlyEnabled" value={bagOnly ? 'true' : 'false'} />
      {bagOnly && <FormField name="bagOnlyPrice" label={T.price} hint={T.priceHint} type="number" min={0} step="0.01" inputMode="decimal" defaultValue={value.bagOnlyPrice === null ? '' : String(value.bagOnlyPrice)} required />}
    </fieldset>
  );
}
