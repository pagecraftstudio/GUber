'use client';
import { useId, useMemo, useState } from 'react';
import type { Place } from '@/features/places/types';
import { controlClass } from '@/ds/primitives/Input';
import { useDashLang } from './lang';
import { ROUTE_UI } from './messages';

/**
 * Free-text place name with an optional governorate -> city picker. Picking a city fills the text (in the dashboard language);
 * the text is what is submitted. The place id is derived by the database from the name, never sent from here.
 */
export function PlaceField({ name, label, defaultValue, error, places, disabled }: { name: string; label: string; defaultValue?: string; error?: string | null; places: Place[]; disabled?: boolean }) {
  const id = useId();
  const lang = useDashLang();
  const L = ROUTE_UI[lang];
  const [value, setValue] = useState(defaultValue ?? '');
  const [gov, setGov] = useState('');
  const label_ = (p: Place) => (lang === 'ar' ? p.nameAr : p.nameEn);
  const govs = useMemo(() => places.filter((p) => p.kind === 'governorate'), [places]);
  const cities = useMemo(() => places.filter((p) => p.kind === 'city' && p.parentId === gov), [places, gov]);
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={id} className="text-sm font-medium text-ink-primary">{label}<span aria-hidden="true" className="ms-1 text-ink-muted">*</span></label>
      <input id={id} name={name} required value={value} onChange={(e) => setValue(e.target.value)} aria-invalid={error ? true : undefined} aria-describedby={error ? `${id}-e` : undefined} className={controlClass(!!error)} />
      {govs.length > 0 && !disabled && (
        <div className="grid grid-cols-2 gap-2">
          <select aria-label={`${label}: ${L.governorate}`} value={gov} onChange={(e) => setGov(e.target.value)} className={controlClass(false)}>
            <option value="">{L.governorate}</option>
            {govs.map((g) => <option key={g.id} value={g.id}>{label_(g)}</option>)}
          </select>
          <select aria-label={`${label}: ${L.city}`} value="" disabled={!gov} onChange={(e) => { const c = cities.find((x) => x.id === e.target.value); if (c) setValue(label_(c)); }} className={controlClass(false)}>
            <option value="">{L.city}</option>
            {cities.map((c) => <option key={c.id} value={c.id}>{label_(c)}</option>)}
          </select>
        </div>
      )}
      {error && <p id={`${id}-e`} className="text-[13px] text-status-error-fg">{error}</p>}
    </div>
  );
}
