import { z } from 'zod';
import { localizedTextSchema } from '@/lib/validation/common';

/**
 * Free-layout section (builder B1). A `free` section holds absolutely positioned text and image elements on a 12-column grid with
 * fixed-height rows. Bounded integers, enums and a validated hex colour: never CSS, never HTML, so the page cannot be broken or
 * made to run anything. x is counted from the INLINE START (the right edge in Arabic). Below the tablet breakpoint the renderer
 * stacks the elements in reading order instead of shrinking the desktop picture. The database re-checks every bound (0126).
 * Pure; shared by the write schema, the renderer and (later) the editor.
 */
export const GRID_COLS = 12;
export const ROW_PX = 24;
export const MIN_ROWS = 4;
export const MAX_ROWS = 80;
export const MAX_ELEMENTS = 40;
export const FONT_MIN = 12;
export const FONT_MAX = 96;
export const WEIGHTS = ['normal', 'medium', 'bold'] as const;
export const TEXT_ALIGNS = ['start', 'center', 'end'] as const;
export const FITS = ['cover', 'contain'] as const;
export const ELEMENT_KINDS = ['text', 'image'] as const;

const loc = (max: number) => localizedTextSchema(max);
export const textStyleWrite = z.strictObject({
  color: z.string().regex(/^#[0-9a-fA-F]{6}$/, 'invalid_color').optional(),
  size: z.number().int().min(FONT_MIN).max(FONT_MAX).optional(),
  weight: z.enum(WEIGHTS).optional(),
  italic: z.boolean().optional(),
  underline: z.boolean().optional(),
  align: z.enum(TEXT_ALIGNS).optional(),
});

const elementBase = {
  id: z.string().regex(/^[a-z0-9-]{1,24}$/, 'invalid_id'),
  x: z.number().int().min(0).max(GRID_COLS - 1),
  y: z.number().int().min(0).max(MAX_ROWS - 1),
  w: z.number().int().min(1).max(GRID_COLS),
  h: z.number().int().min(1).max(MAX_ROWS),
  z: z.number().int().min(0).max(50),
};
export const layoutElementWrite = z.discriminatedUnion('kind', [
  z.strictObject({ kind: z.literal('text'), ...elementBase, text: loc(1000).optional(), text_style: textStyleWrite.optional() }),
  z.strictObject({ kind: z.literal('image'), ...elementBase, image_media_id: z.uuid().optional(), alt: loc(200).optional(), fit: z.enum(FITS).optional() }),
]);
export type LayoutElement = z.output<typeof layoutElementWrite>;

export const layoutWrite = z
  .strictObject({ rows: z.number().int().min(MIN_ROWS).max(MAX_ROWS), elements: z.array(layoutElementWrite).max(MAX_ELEMENTS) })
  .superRefine((l, ctx) => {
    const ids = new Set<string>();
    l.elements.forEach((e, i) => {
      if (ids.has(e.id)) ctx.addIssue({ code: 'custom', message: 'duplicate_id', path: ['elements', i, 'id'] });
      ids.add(e.id);
      if (e.x + e.w > GRID_COLS) ctx.addIssue({ code: 'custom', message: 'outside_grid', path: ['elements', i, 'w'] });
      if (e.y + e.h > l.rows) ctx.addIssue({ code: 'custom', message: 'outside_section', path: ['elements', i, 'h'] });
    });
  });
export type SectionLayout = z.output<typeof layoutWrite>;

/** Read side: lenient. Elements that do not parse are dropped one by one, so one bad element never hides the section. */
export function readLayout(raw: unknown): SectionLayout | null {
  const o = raw && typeof raw === 'object' ? (raw as { rows?: unknown; elements?: unknown }) : null;
  if (!o || !Array.isArray(o.elements)) return null;
  const rows = typeof o.rows === 'number' && Number.isInteger(o.rows) ? Math.min(MAX_ROWS, Math.max(MIN_ROWS, o.rows)) : MIN_ROWS;
  const elements = o.elements.slice(0, MAX_ELEMENTS).flatMap((e) => {
    const r = layoutElementWrite.safeParse(e);
    return r.success && r.data.x + r.data.w <= GRID_COLS && r.data.y + r.data.h <= rows ? [r.data] : [];
  });
  return { rows, elements };
}

/** Reading order: top to bottom, then from the inline start. Used for the phone layout and the DOM order (screen readers); z only decides what is on top. */
export const stackOrder = <T extends { x: number; y: number }>(els: readonly T[]): T[] => [...els].sort((a, b) => a.y - b.y || a.x - b.x);
