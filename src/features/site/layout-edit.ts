import { GRID_COLS, MAX_ELEMENTS, MAX_ROWS, MIN_ROWS, type LayoutElement, type SectionLayout } from './section-layout';

/** Pure edits of a free layout (builder B3). Every result stays inside the grid and the section, so the strict schema always accepts it. */
type El = LayoutElement;
const clamp = (n: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, n));
const fit = (e: El, rows: number): El => {
  const w = clamp(e.w, 1, GRID_COLS), h = clamp(e.h, 1, rows);
  return { ...e, w, h, x: clamp(e.x, 0, GRID_COLS - w), y: clamp(e.y, 0, rows - h) };
};
const patch = (l: SectionLayout, id: string, f: (e: El) => El): SectionLayout => ({ ...l, elements: l.elements.map((e) => (e.id === id ? fit(f(e), l.rows) : e)) });

export const addText = (l: SectionLayout, id: string): SectionLayout =>
  l.elements.length >= MAX_ELEMENTS ? l : { ...l, elements: [...l.elements, fit({ kind: 'text', id, x: 0, y: 0, w: 6, h: 2, z: Math.min(50, l.elements.length), text: { en: 'Text', ar: 'نص' } }, l.rows)] };
export const moveBy = (l: SectionLayout, id: string, dx: number, dy: number) => patch(l, id, (e) => ({ ...e, x: e.x + dx, y: e.y + dy }));
export const resizeBy = (l: SectionLayout, id: string, dw: number, dh: number) => patch(l, id, (e) => ({ ...e, w: e.w + dw, h: e.h + dh }));
export const place = (l: SectionLayout, id: string, x: number, y: number, w: number, h: number) => patch(l, id, (e) => ({ ...e, x, y, w, h }));
export const edit = (l: SectionLayout, id: string, f: (e: El) => El) => patch(l, id, f);
export const remove = (l: SectionLayout, id: string): SectionLayout => ({ ...l, elements: l.elements.filter((e) => e.id !== id) });
/** Section height in rows; never smaller than the lowest element reaches. */
export const setRows = (l: SectionLayout, rows: number): SectionLayout => ({ ...l, rows: clamp(Math.round(rows), Math.max(MIN_ROWS, ...l.elements.map((e) => e.y + e.h)), MAX_ROWS) });
export const newId = (l: SectionLayout): string => { let n = l.elements.length + 1; while (l.elements.some((e) => e.id === `e${n}`)) n++; return `e${n}`; };

/** Undo/redo as two stacks of whole layouts (small: at most 40 elements). */
export type History = { past: SectionLayout[]; now: SectionLayout; future: SectionLayout[] };
export const start = (now: SectionLayout): History => ({ past: [], now, future: [] });
export const commit = (h: History, next: SectionLayout): History => ({ past: [...h.past, h.now].slice(-50), now: next, future: [] });
export const undo = (h: History): History => (h.past.length ? { past: h.past.slice(0, -1), now: h.past[h.past.length - 1]!, future: [h.now, ...h.future] } : h);
export const redo = (h: History): History => (h.future.length ? { past: [...h.past, h.now], now: h.future[0]!, future: h.future.slice(1) } : h);
