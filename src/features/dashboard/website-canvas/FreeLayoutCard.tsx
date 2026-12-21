'use client';
import { useRef, useState, type KeyboardEvent, type PointerEvent } from 'react';
import { Redo2, Trash2, Type, Undo2 } from 'lucide-react';
import { SaveStatus, viewOfForm } from '@/components/dashboard/SaveStatus';
import type { DraftSection } from '@/features/website/pages-types';
import { GRID_COLS, MAX_ELEMENTS, MAX_ROWS, MIN_ROWS, readLayout, type LayoutElement, type SectionLayout } from '@/features/site/section-layout';
import { addText, commit, edit, moveBy, newId, place, redo, remove, resizeBy, setRows, start, undo, type History } from '@/features/site/layout-edit';
import { setSectionLayoutFormAction } from '../website-actions';
import { useActionForm } from '../useActionForm';
import { useDashLang } from '../lang';

const ROW_H = 12; // preview pixels per row
const btn = 'inline-flex items-center gap-1 rounded-ds-md border border-line-default px-2 py-1 text-xs hover:bg-surface-sunken disabled:opacity-50';
const inp = 'w-14 rounded-ds-md border border-line-default bg-surface-page px-1.5 py-1 text-xs';
type Drag = { id: string; mode: 'move' | 'size'; px: number; py: number; x: number; y: number; w: number; h: number; dx: number; dy: number };

/** Editor of a free section (B3): a grid preview with drag, resize and keyboard nudging, exact numbers, section height, undo/redo. Every change saves at once. */
export function FreeLayoutCard({ section }: { section: DraftSection }) {
  const lang = useDashLang(), ar = lang === 'ar';
  const t = (en: string, a: string) => (ar ? a : en);
  const [h, setH] = useState<History>(() => start(readLayout(section.content.layout) ?? { rows: 8, elements: [] }));
  const [sel, setSel] = useState<string | null>(null);
  const [drag, setDrag] = useState<Drag | null>(null);
  const box = useRef<HTMLDivElement>(null);
  const { state, pending, ref, onSubmit, submit } = useActionForm(setSectionLayoutFormAction);
  const save = (l: SectionLayout) => {
    const fd = new FormData();
    fd.set('pageId', section.pageId); fd.set('sectionId', section.id); fd.set('layout', JSON.stringify(l));
    submit(fd);
  };
  const apply = (next: SectionLayout) => { setH((p) => commit(p, next)); save(next); };
  const L = h.now;
  const el = L.elements.find((e) => e.id === sel) ?? null;
  const live = (e: LayoutElement) => (drag?.id === e.id ? (drag.mode === 'move' ? { ...e, x: drag.x + drag.dx, y: drag.y + drag.dy } : { ...e, w: drag.w + drag.dx, h: drag.h + drag.dy }) : e);

  const down = (e: PointerEvent, id: string, mode: Drag['mode']) => {
    const o = L.elements.find((x) => x.id === id); if (!o) return;
    e.stopPropagation(); e.currentTarget.setPointerCapture?.(e.pointerId);
    setSel(id); setDrag({ id, mode, px: e.clientX, py: e.clientY, x: o.x, y: o.y, w: o.w, h: o.h, dx: 0, dy: 0 });
  };
  const move = (e: PointerEvent) => {
    if (!drag) return;
    const cw = (box.current?.clientWidth ?? 288) / GRID_COLS;
    const sign = ar ? -1 : 1;
    setDrag({ ...drag, dx: Math.round(((e.clientX - drag.px) * sign) / cw), dy: Math.round((e.clientY - drag.py) / ROW_H) });
  };
  const up = () => {
    if (!drag) return;
    const d = drag; setDrag(null);
    if (!d.dx && !d.dy) return;
    apply(d.mode === 'move' ? place(L, d.id, d.x + d.dx, d.y + d.dy, d.w, d.h) : place(L, d.id, d.x, d.y, d.w + d.dx, d.h + d.dy));
  };
  const key = (e: KeyboardEvent, id: string) => {
    const s = e.shiftKey, step = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key] as [number, number] | undefined;
    if (step) {
      e.preventDefault();
      const dx = ar ? -step[0] : step[0];
      apply(s ? resizeBy(L, id, dx, step[1]) : moveBy(L, id, dx, step[1]));
    } else if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); apply(remove(L, id)); setSel(null); }
  };
  const num = (v: string) => Math.round(Number(v));
  const set = (patch: Partial<Pick<LayoutElement, 'x' | 'y' | 'w' | 'h'>>) => el && apply(place(L, el.id, patch.x ?? el.x, patch.y ?? el.y, patch.w ?? el.w, patch.h ?? el.h));
  const setText = (lang2: 'en' | 'ar', v: string) => el && el.kind === 'text' && apply(edit(L, el.id, (e) => (e.kind === 'text' ? { ...e, text: { ...e.text, [lang2]: v } } : e)));

  return (
    <form ref={ref} onSubmit={onSubmit} className="mb-3 space-y-3 rounded-ds-md border border-line-default bg-surface-page p-3">
      <h3 className="text-xs font-semibold text-ink-secondary">{t('Free layout', 'تصميم حر')}</h3>
      <div className="flex flex-wrap gap-1">
        <button type="button" className={btn} disabled={L.elements.length >= MAX_ELEMENTS} onClick={() => { const id = newId(L); apply(addText(L, id)); setSel(id); }}><Type size={14} aria-hidden="true" />{t('Add text box', 'إضافة مربع نص')}</button>
        <button type="button" className={btn} disabled={!h.past.length} onClick={() => { const n = undo(h); setH(n); save(n.now); }}><Undo2 size={14} aria-hidden="true" />{t('Undo', 'تراجع')}</button>
        <button type="button" className={btn} disabled={!h.future.length} onClick={() => { const n = redo(h); setH(n); save(n.now); }}><Redo2 size={14} aria-hidden="true" />{t('Redo', 'إعادة')}</button>
      </div>
      <div ref={box} role="group" aria-label={t('Layout grid. Arrow keys move the selected box, Shift plus arrows resize it.', 'شبكة التصميم. الأسهم تحرك المربع المحدد وShift مع الأسهم تغيّر حجمه.')}
        style={{ height: L.rows * ROW_H, backgroundSize: `calc(100% / ${GRID_COLS}) ${ROW_H}px` }}
        className="relative touch-none overflow-hidden rounded-ds-md border border-line-default bg-surface-card [background-image:linear-gradient(to_right,var(--ds-border-hairline,#0001)_1px,transparent_1px),linear-gradient(to_bottom,var(--ds-border-hairline,#0001)_1px,transparent_1px)]"
        onPointerMove={move} onPointerUp={up} onPointerCancel={() => setDrag(null)} onClick={() => setSel(null)}>
        {L.elements.map((e0) => {
          const e = live(e0);
          const label = e.kind === 'text' ? (ar ? e.text?.ar || e.text?.en : e.text?.en || e.text?.ar) || t('Text', 'نص') : t('Image', 'صورة');
          return (
            <div key={e.id} role="button" tabIndex={0} aria-pressed={sel === e.id} aria-label={`${label}, ${t('column', 'عمود')} ${e.x + 1}, ${t('row', 'صف')} ${e.y + 1}, ${e.w}×${e.h}`}
              onClick={(ev) => { ev.stopPropagation(); setSel(e.id); }} onFocus={() => setSel(e.id)} onKeyDown={(ev) => key(ev, e.id)} onPointerDown={(ev) => down(ev, e.id, 'move')}
              style={{ insetInlineStart: `${(e.x / GRID_COLS) * 100}%`, top: e.y * ROW_H, width: `${(e.w / GRID_COLS) * 100}%`, height: e.h * ROW_H, zIndex: e.z }}
              className={`absolute cursor-move overflow-hidden rounded border bg-surface-sunken/80 px-1 text-[10px] leading-tight ${sel === e.id ? 'border-line-strong ring-2 ring-line-strong' : 'border-line-default'}`}>
              {label}
              {sel === e.id ? <span aria-hidden="true" onPointerDown={(ev) => down(ev, e.id, 'size')} className="absolute bottom-0 end-0 size-3 cursor-nwse-resize bg-ink-primary" /> : null}
            </div>
          );
        })}
      </div>
      <label className="flex items-center gap-2 text-xs text-ink-secondary">{t('Height (rows)', 'الارتفاع (صفوف)')}
        <input type="number" className={inp} min={MIN_ROWS} max={MAX_ROWS} key={L.rows} defaultValue={L.rows} onBlur={(e) => { const n = setRows(L, num(e.target.value)); if (n.rows !== L.rows) apply(n); }} />
      </label>
      {el ? (
        <div className="space-y-2 border-t border-line-hairline pt-2">
          {el.kind === 'text' ? (['en', 'ar'] as const).map((l) => (
            <label key={l} className="block text-xs text-ink-secondary">{l === 'en' ? 'English' : 'العربية'}
              <textarea dir={l === 'ar' ? 'rtl' : 'ltr'} rows={2} maxLength={1000} key={`${el.id}:${l}:${el.text?.[l] ?? ''}`} defaultValue={el.text?.[l] ?? ''}
                onBlur={(e) => { if (e.target.value !== (el.text?.[l] ?? '')) setText(l, e.target.value); }} className="mt-1 w-full rounded-ds-md border border-line-default bg-surface-page px-2 py-1 text-sm" />
            </label>
          )) : null}
          <div className="flex flex-wrap items-center gap-2 text-xs text-ink-secondary">
            {(['x', 'y', 'w', 'h'] as const).map((k) => (
              <label key={k} className="flex items-center gap-1">{{ x: t('Column', 'العمود'), y: t('Row', 'الصف'), w: t('Width', 'العرض'), h: t('Height', 'الارتفاع') }[k]}
                <input type="number" className={inp} min={k === 'x' || k === 'y' ? 0 : 1} key={`${el.id}:${k}:${el[k]}`} defaultValue={el[k]}
                  onBlur={(e) => { const n = num(e.target.value); if (Number.isFinite(n) && n !== el[k]) set({ [k]: n }); }} />
              </label>
            ))}
          </div>
          <button type="button" className={`${btn} text-status-error-fg`} onClick={() => { apply(remove(L, el.id)); setSel(null); }}><Trash2 size={14} aria-hidden="true" />{t('Delete box', 'حذف المربع')}</button>
        </div>
      ) : null}
      <button type="button" className={`${btn} text-status-error-fg`} disabled={!L.elements.length}
        onClick={() => { if (window.confirm(t('Remove everything in this section?', 'مسح كل اللي في القسم ده؟'))) { apply({ ...L, elements: [] }); setSel(null); } }}>{t('Clear layout', 'مسح التصميم')}</button>
      <SaveStatus view={viewOfForm(state, pending)} />
    </form>
  );
}
