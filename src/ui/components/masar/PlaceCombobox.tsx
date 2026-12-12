'use client';
import { useEffect, useId, useRef, useState } from 'react';
import { useFieldControl } from '@/ds/primitives/Field';
import { controlClass } from '@/ds/primitives/Input';

export type PlaceOption = { key: string; label: string; hint?: string };
type Row = { slug: string; name_ar: string; name_en: string; governorate_ar: string; governorate_en: string; match: 'text' | 'near'; distance_km: number | null };

/**
 * Free-text place box with suggestions from /api/public/places (text matches first, then "near" cities). Typing is the value: the parent searches by that text,
 * the server resolves it to a place. With an empty box it offers `defaults` (places that already have trips). Standard ARIA combobox with a listbox.
 */
export function PlaceCombobox({ value, onChange, defaults, ar, placeholder, nearLabel }: { value: string; onChange: (v: string) => void; defaults: PlaceOption[]; ar: boolean; placeholder: string; nearLabel: string }) {
  const { id, 'aria-describedby': describedBy } = useFieldControl({});
  const listId = useId();
  const [open, setOpen] = useState(false);
  const [rows, setRows] = useState<Row[]>([]);
  const [active, setActive] = useState(-1);
  const seq = useRef(0);

  useEffect(() => {
    const q = value.trim();
    if (!open || !q) { setRows([]); return; }
    const n = ++seq.current;
    const timer = setTimeout(() => {
      fetch(`/api/public/places?q=${encodeURIComponent(q)}`)
        .then((r) => (r.ok ? r.json() : { data: [] }))
        .then((j: { data?: Row[] }) => { if (n === seq.current) setRows(j.data ?? []); })
        .catch(() => { if (n === seq.current) setRows([]); });
    }, 200);
    return () => clearTimeout(timer);
  }, [value, open]);

  const options: PlaceOption[] = value.trim()
    ? rows.map((r) => ({ key: `${r.match}:${r.slug}`, label: ar ? r.name_ar : r.name_en, hint: r.match === 'near' ? `${nearLabel} · ${r.distance_km} km` : (ar ? r.governorate_ar : r.governorate_en) }))
    : defaults;
  const pick = (o: PlaceOption) => { onChange(o.label); setOpen(false); setActive(-1); };

  return (
    <div className="relative">
      <input id={id} aria-describedby={describedBy} role="combobox" aria-expanded={open && options.length > 0} aria-controls={listId} aria-autocomplete="list"
        aria-activedescendant={active >= 0 ? `${listId}-${active}` : undefined} autoComplete="off" placeholder={placeholder} value={value}
        onChange={(e) => { onChange(e.target.value); setOpen(true); setActive(-1); }} onFocus={() => setOpen(true)} onBlur={() => setTimeout(() => setOpen(false), 120)}
        onKeyDown={(e) => {
          if (e.key === 'ArrowDown') { e.preventDefault(); setOpen(true); setActive((a) => Math.min(a + 1, options.length - 1)); }
          else if (e.key === 'ArrowUp') { e.preventDefault(); setActive((a) => Math.max(a - 1, 0)); }
          else if (e.key === 'Enter' && open && active >= 0 && options[active]) { e.preventDefault(); pick(options[active]!); }
          else if (e.key === 'Escape') setOpen(false);
        }}
        className={controlClass(false, 'lg')} />
      <ul id={listId} role="listbox" hidden={!open || options.length === 0} className="absolute z-20 mt-1 max-h-64 w-full overflow-auto rounded-xl border border-line-default bg-surface-card py-1 shadow-lg">
        {options.map((o, i) => (
          <li key={o.key} id={`${listId}-${i}`} role="option" aria-selected={i === active} onMouseDown={(e) => { e.preventDefault(); pick(o); }}
            className={`flex cursor-pointer items-baseline justify-between gap-3 px-3 py-2 text-sm ${i === active ? 'bg-surface-page' : ''}`}>
            <span>{o.label}</span>{o.hint && <span className="text-xs text-ink-muted">{o.hint}</span>}
          </li>
        ))}
      </ul>
    </div>
  );
}
