import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { Sections } from './Sections';
import { layoutWrite, readLayout, stackOrder } from './section-layout';
import { parseSectionContent } from '@/features/website/content-schema';

const IMG = '00000000-0000-4000-8000-000000000701';
const media = { [IMG]: { path: 'c/website_image/h.png', mime: 'image/png' } };
const ctx = (locale: 'en' | 'ar' = 'en') => ({ site: { schema_version: 1, settings: {}, pages: [], media }, locale, supabaseUrl: 'https://x.supabase.co', trips: [] }) as never;
const t = (id: string, o: Record<string, unknown> = {}) => ({ id, kind: 'text', x: 0, y: 0, w: 6, h: 2, z: 0, text: { en: id }, ...o });
const render = (layout: unknown, locale: 'en' | 'ar' = 'en') => renderToStaticMarkup(<Sections sections={[{ type: 'free', content: { layout } }]} ctx={ctx(locale)} />);

describe('free layout schema', () => {
  it('accepts a valid layout', () => { expect(layoutWrite.safeParse({ rows: 10, elements: [t('a'), { id: 'b', kind: 'image', x: 6, y: 0, w: 6, h: 6, z: 1, image_media_id: IMG, fit: 'cover' }] }).success).toBe(true); });
  it.each([
    ['outside the grid', { rows: 10, elements: [t('a', { x: 8, w: 6 })] }],
    ['outside the section', { rows: 4, elements: [t('a', { y: 3, h: 3 })] }],
    ['duplicate ids', { rows: 10, elements: [t('a'), t('a', { x: 6 })] }],
    ['bad colour (CSS injection)', { rows: 10, elements: [t('a', { text_style: { color: 'red;background:url(x)' } })] }],
    ['font too big', { rows: 10, elements: [t('a', { text_style: { size: 200 } })] }],
    ['unknown key', { rows: 10, elements: [t('a', { onclick: 'x' })] }],
    ['too many rows', { rows: 500, elements: [] }],
    ['41 elements', { rows: 80, elements: Array.from({ length: 41 }, (_, i) => t(`e${i}`)) }],
    ['text element with an image key', { rows: 10, elements: [t('a', { image_media_id: IMG })] }],
  ])('refuses %s', (_n, layout) => { expect(layoutWrite.safeParse(layout).success).toBe(false); });
  it('the section write schema carries the layout and refuses extra keys', () => {
    expect(parseSectionContent('free', { layout: { rows: 6, elements: [t('a')] } }).success).toBe(true);
    expect(parseSectionContent('free', { layout: { rows: 6, elements: [] }, html: '<b>' }).success).toBe(false);
  });
});

describe('readLayout and stackOrder', () => {
  it('drops a bad element, keeps the good ones, clamps rows', () => {
    const l = readLayout({ rows: 9999, elements: [t('ok'), t('bad', { x: 99 }), 'junk'] })!;
    expect(l.elements.map((e) => e.id)).toEqual(['ok']); expect(l.rows).toBe(80);
  });
  it('reading order is top to bottom then from the inline start', () => {
    expect(stackOrder([{ x: 6, y: 0, id: 'b' }, { x: 0, y: 4, id: 'c' }, { x: 0, y: 0, id: 'a' }]).map((e) => e.id)).toEqual(['a', 'b', 'c']);
  });
});

describe('free section renderer', () => {
  it('renders in reading order, positions on md+, stacks on phones', () => {
    const html = render({ rows: 10, elements: [t('second', { y: 4 }), t('first', { y: 0 })] });
    expect(html.indexOf('first')).toBeLessThan(html.indexOf('second'));
    expect(html).toContain('md:absolute'); expect(html).toContain('flex flex-col'); expect(html).toContain('[inset-inline-start:');   // logical: Arabic mirrors
    expect(html).toContain('--rows:10');
  });
  it('text style: validated colour, size variable, weight and alignment classes; text is escaped', () => {
    const html = render({ rows: 10, elements: [t('x', { text: { en: '<img src=x onerror=alert(1)>' }, text_style: { color: '#ff0000', size: 40, weight: 'bold', align: 'center', underline: true } })] });
    expect(html).toContain('color:#ff0000'); expect(html).toContain('--fs:40px'); expect(html).toContain('font-bold'); expect(html).toContain('text-center'); expect(html).toContain('underline');
    expect(html).not.toContain('<img src=x'); expect(html).toContain('&lt;img');
  });
  it('picks the Arabic text in an Arabic page and skips empty text', () => {
    const html = render({ rows: 10, elements: [t('a', { text: { en: 'Hello', ar: 'مرحبا' } }), t('empty', { text: {}, y: 3 })] }, 'ar');
    expect(html).toContain('مرحبا'); expect(html).not.toContain('Hello'); expect(html).not.toContain('--y:3');
  });
  it('image: from the media map, fit class, SVG or unknown media is never drawn', () => {
    const el = { id: 'i', kind: 'image', x: 0, y: 0, w: 6, h: 6, z: 0, image_media_id: IMG, fit: 'contain' };
    const html = render({ rows: 10, elements: [el] });
    expect(html).toContain('<img'); expect(html).toContain('object-contain');
    expect(render({ rows: 10, elements: [{ ...el, image_media_id: '00000000-0000-4000-8000-000000000999' }] })).not.toContain('<img');
  });
  it('an empty or unreadable layout renders nothing', () => { expect(render({ rows: 10, elements: [] })).toBe(''); expect(render('junk')).toBe(''); });
});
