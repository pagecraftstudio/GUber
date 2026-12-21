import { describe, expect, it } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { parseSectionContent, managedKeys } from '@/features/website/content-schema';
import { textStyleCss, compactTextStyle } from './text-style';
import { Sections } from './Sections';

describe('text styles (B2b)', () => {
  it('css: valid style maps, invalid gives nothing', () => {
    expect(textStyleCss({ title: { color: '#ff0000', size: 40, weight: 'bold', italic: true, align: 'center' } }, 'title'))
      .toEqual({ color: '#ff0000', fontSize: '40px', fontWeight: 700, fontStyle: 'italic', textAlign: 'center' });
    expect(textStyleCss({ title: { color: 'red;x:y' } }, 'title')).toEqual({});
    expect(textStyleCss(null, 'body')).toEqual({});
  });
  it('write schema is strict and the key is managed', () => {
    expect(parseSectionContent('about', { text_styles: { title: { color: '#112233' } } }).success).toBe(true);
    expect(parseSectionContent('about', { text_styles: { title: { color: 'javascript:1' } } }).success).toBe(false);
    expect(parseSectionContent('about', { text_styles: { title: { size: 5 } } }).success).toBe(false);
    expect(parseSectionContent('about', { text_styles: { nope: {} } }).success).toBe(false);
    expect(managedKeys('about')).toContain('text_styles');
  });
  it('compact drops empties', () => { expect(compactTextStyle({ italic: false as never, size: 20 })).toEqual({ size: 20 }); });
  it('renderer applies the style to the heading', () => {
    const html = renderToStaticMarkup(<Sections sections={[{ type: 'about', content: { title: { en: 'Hi' }, text_styles: { title: { color: '#ff0000', size: 40 } } } }]} ctx={{ locale: 'en', site: { media: {}, settings: {} }, routes: [], trips: [], supabaseUrl: '' } as never} />);
    expect(html).toContain('color:#ff0000');
    expect(html).toContain('font-size:40px');
  });
});
