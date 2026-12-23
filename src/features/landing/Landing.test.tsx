import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it, vi } from 'vitest';

vi.mock('@/components/seo/HomeCoverage', () => ({ HomeCoverage: () => null }));
import { Landing } from './Landing';

describe('Landing', () => {
  for (const [l, book, dir] of [['ar', '/book', 'rtl'], ['en', '/en/book', 'ltr']] as const) {
    it(`${l}: one h1, book + partners doors, single language`, () => {
      const html = renderToStaticMarkup(<Landing locale={l} />);
      expect(html.match(/<h1/g)).toHaveLength(1);
      expect(html).toContain(`dir="${dir}"`);
      expect(html).toContain(`href="${book}"`);
      expect(html).toContain('href="/partners"');
      expect(html).toContain(l === 'ar' ? 'href="/agents"' : 'href="/en/agents"');
      expect(html).toContain('application/ld+json');
    });
  }
});
