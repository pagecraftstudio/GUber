'use client';
import { useState } from 'react';
import { SaveStatus, viewOfForm } from '@/components/dashboard/SaveStatus';
import type { DraftSection } from '@/features/website/pages-types';
import { FONT_MAX, FONT_MIN, TEXT_ALIGNS, WEIGHTS } from '@/features/site/section-layout';
import { TEXT_FIELDS_BY_TYPE, type TextField, type TextStyle } from '@/features/site/text-style';
import { contrast } from '@/ds/contrast';
import { setTextStyleFormAction } from '../website-actions';
import { useActionForm } from '../useActionForm';
import { useDashLang } from '../lang';

type Bi = { en: string; ar: string };
const FIELD: Record<TextField, Bi> = { title: { en: 'Heading', ar: 'العنوان' }, subtitle: { en: 'Subheading', ar: 'العنوان الفرعي' }, body: { en: 'Text', ar: 'النص' }, caption: { en: 'Caption', ar: 'التعليق' } };
const WT: Record<(typeof WEIGHTS)[number], Bi> = { normal: { en: 'Regular', ar: 'عادي' }, medium: { en: 'Medium', ar: 'متوسط' }, bold: { en: 'Bold', ar: 'عريض' } };
const AL: Record<(typeof TEXT_ALIGNS)[number], Bi> = { start: { en: 'Start', ar: 'البداية' }, center: { en: 'Centre', ar: 'الوسط' }, end: { en: 'End', ar: 'النهاية' } };
const pill = (on: boolean) => `rounded-ds-md border px-2.5 py-1 text-xs transition-colors duration-(--duration-ds-feedback) disabled:opacity-60 ${on ? 'border-line-strong bg-surface-sunken font-medium' : 'border-line-default hover:bg-surface-sunken'}`;

/** Per-text style of ONE section (B2b): pick a text, then colour, size, weight, italic, underline, alignment. Each change saves at once. */
export function TextStyleCard({ section }: { section: DraftSection }) {
  const lang = useDashLang();
  const fields = TEXT_FIELDS_BY_TYPE[section.type as keyof typeof TEXT_FIELDS_BY_TYPE] ?? [];
  const stored = (section.content.text_styles ?? {}) as Partial<Record<TextField, TextStyle>>;
  const [field, setField] = useState<TextField>(fields[0] ?? 'title');
  const [local, setLocal] = useState(stored);
  const { state, pending, ref, onSubmit, submit } = useActionForm(setTextStyleFormAction);
  if (fields.length === 0) return null;
  const cur: TextStyle = local[field] ?? {};
  const t = (b: Bi) => b[lang];
  const change = (patch: Partial<TextStyle>) => {
    const next = { ...cur, ...patch };
    for (const k of Object.keys(next) as (keyof TextStyle)[]) if (next[k] === undefined) delete next[k];
    setLocal((l) => ({ ...l, [field]: next }));
    const fd = new FormData();
    fd.set('pageId', section.pageId); fd.set('sectionId', section.id); fd.set('field', field); fd.set('style', JSON.stringify(next));
    submit(fd);
  };
  // Warn only: the section background is not known here, so check against white, the common case.
  const low = cur.color && contrast(cur.color, '#ffffff') < 4.5;
  return (
    <form ref={ref} onSubmit={onSubmit} className="mb-3 space-y-3 rounded-ds-md border border-line-default bg-surface-page p-3">
      <h3 className="text-xs font-semibold text-ink-secondary">{lang === 'ar' ? 'شكل النص' : 'Text style'}</h3>
      {fields.length > 1 ? (
        <div role="group" aria-label={lang === 'ar' ? 'النص' : 'Text'} className="flex flex-wrap gap-1">
          {fields.map((f) => <button key={f} type="button" aria-pressed={field === f} onClick={() => setField(f)} className={pill(field === f)}>{t(FIELD[f])}</button>)}
        </div>
      ) : null}
      <div className="flex flex-wrap items-center gap-3">
        <label className="flex items-center gap-1.5 text-xs text-ink-secondary">{lang === 'ar' ? 'اللون' : 'Colour'}
          <input type="color" value={cur.color ?? '#000000'} disabled={pending} onChange={(e) => change({ color: e.target.value })} className="h-7 w-10 rounded-ds-md border border-line-default" />
        </label>
        <button type="button" disabled={pending || !cur.color} onClick={() => change({ color: undefined })} className={pill(false)}>{lang === 'ar' ? 'اللون الافتراضي' : 'Default colour'}</button>
        <label className="flex items-center gap-1.5 text-xs text-ink-secondary">{lang === 'ar' ? 'الحجم' : 'Size'}
          <input type="number" min={FONT_MIN} max={FONT_MAX} defaultValue={cur.size ?? ''} key={`${field}:${cur.size ?? ''}`} disabled={pending} placeholder="auto"
            onBlur={(e) => { const n = Math.round(Number(e.target.value)); change({ size: e.target.value && n >= FONT_MIN && n <= FONT_MAX ? n : undefined }); }}
            className="w-16 rounded-ds-md border border-line-default bg-surface-page px-2 py-1 text-xs" />
        </label>
      </div>
      {low ? <p role="status" className="text-xs text-status-warning-fg">{lang === 'ar' ? 'اللون ده ممكن يبقى صعب القراءة على الخلفية البيضاء' : 'This colour may be hard to read on a white background'}</p> : null}
      <div role="group" aria-label={lang === 'ar' ? 'السُّمك' : 'Weight'} className="flex flex-wrap gap-1">
        {WEIGHTS.map((w) => <button key={w} type="button" aria-pressed={cur.weight === w} disabled={pending} onClick={() => change({ weight: cur.weight === w ? undefined : w })} className={pill(cur.weight === w)}>{t(WT[w])}</button>)}
        <button type="button" aria-pressed={!!cur.italic} disabled={pending} onClick={() => change({ italic: cur.italic ? undefined : true })} className={`${pill(!!cur.italic)} italic`}>{lang === 'ar' ? 'مائل' : 'Italic'}</button>
        <button type="button" aria-pressed={!!cur.underline} disabled={pending} onClick={() => change({ underline: cur.underline ? undefined : true })} className={`${pill(!!cur.underline)} underline`}>{lang === 'ar' ? 'تحته خط' : 'Underline'}</button>
      </div>
      <div role="group" aria-label={lang === 'ar' ? 'المحاذاة' : 'Alignment'} className="flex flex-wrap gap-1">
        {TEXT_ALIGNS.map((a) => <button key={a} type="button" aria-pressed={cur.align === a} disabled={pending} onClick={() => change({ align: cur.align === a ? undefined : a })} className={pill(cur.align === a)}>{t(AL[a])}</button>)}
      </div>
      <SaveStatus view={viewOfForm(state, pending)} />
    </form>
  );
}
