import { z } from 'zod';
import type { CSSProperties } from 'react';
import { textStyleWrite } from './section-layout';
import type { SectionType } from './sections';

/**
 * B2b: per-text style of the existing section text (colour, size, weight, italic, underline, alignment). Stored under the managed key
 * `text_styles`, one entry per text field. Values are validated (hex colour, bounded size, fixed lists), never free CSS.
 */
export type TextField = 'title' | 'subtitle' | 'body' | 'caption';
export const TEXT_FIELDS_BY_TYPE: Partial<Record<SectionType, readonly TextField[]>> = {
  hero: ['title', 'subtitle'], about: ['title', 'body'], features: ['title'], routes: ['title'], trips: ['title'],
  faq: ['title'], contact: ['title'], subscriptions: ['title'], rich_text: ['body'], image: ['caption'],
};
export const textStylesWrite = z.strictObject({
  title: textStyleWrite.optional(), subtitle: textStyleWrite.optional(), body: textStyleWrite.optional(), caption: textStyleWrite.optional(),
});
export type TextStyle = z.output<typeof textStyleWrite>;

const WEIGHT = { normal: 400, medium: 500, bold: 700 } as const;
/** Inline style for one field; unreadable or invalid input gives {} (the default look), never an error. */
export function textStyleCss(raw: unknown, field: TextField): CSSProperties {
  const o = raw && typeof raw === 'object' ? (raw as Record<string, unknown>)[field] : undefined;
  const r = textStyleWrite.safeParse(o);
  if (!r.success) return {};
  const s = r.data;
  return {
    ...(s.color ? { color: s.color } : {}), ...(s.size ? { fontSize: `${s.size}px` } : {}), ...(s.weight ? { fontWeight: WEIGHT[s.weight] } : {}),
    ...(s.italic ? { fontStyle: 'italic' } : {}), ...(s.underline ? { textDecoration: 'underline' } : {}),
    ...(s.align ? { textAlign: s.align } : {}),
  };
}
/** Drop empty keys so an untouched field stores nothing. */
export function compactTextStyle(s: TextStyle): TextStyle {
  return Object.fromEntries(Object.entries(s).filter(([, v]) => v !== undefined && v !== false && v !== '')) as TextStyle;
}
