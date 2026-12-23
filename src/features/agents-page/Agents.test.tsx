import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { Agents } from './Agents';
import { AGENTS_COPY } from './copy';

describe('Agents page', () => {
  it('copy: both languages same shape and within SEO lengths', () => {
    expect(AGENTS_COPY.ar.features).toHaveLength(AGENTS_COPY.en.features.length);
    expect(AGENTS_COPY.ar.steps).toHaveLength(AGENTS_COPY.en.steps.length);
    for (const l of ['ar', 'en'] as const) { expect(AGENTS_COPY[l].title.length).toBeLessThanOrEqual(120); expect(AGENTS_COPY[l].description.length).toBeLessThanOrEqual(200); }
  });
  for (const l of ['ar', 'en'] as const) {
    it(`${l}: one h1, one language`, () => {
      const html = renderToStaticMarkup(<Agents locale={l} />);
      expect(html.match(/<h1/g)).toHaveLength(1);
      expect(html).toContain(`lang="${l}"`);
    });
  }
});

import { whatsappUrl } from '@/features/landing/Chrome';
describe('whatsappUrl', () => {
  it('normalises Egyptian and international numbers', () => {
    expect(whatsappUrl('01012345678')).toBe('https://wa.me/201012345678');
    expect(whatsappUrl('+20 101 234 5678')).toBe('https://wa.me/201012345678');
    expect(whatsappUrl('0020 101 234 5678', 'hi there')).toBe('https://wa.me/201012345678?text=hi%20there');
  });
});
