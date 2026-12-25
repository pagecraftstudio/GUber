import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { Partners } from './Partners';
import { PARTNERS_COPY } from './copy';

describe('Partners', () => {
  for (const l of ['ar', 'en'] as const) {
    it(`${l}: one h1, one language, SoftwareApplication schema`, () => {
      const html = renderToStaticMarkup(<Partners locale={l} />);
      expect(html.match(/<h1/g)).toHaveLength(1);
      expect(html).toContain(`lang="${l}"`);
      expect(html).toContain('SoftwareApplication');
      expect(html).toContain(PARTNERS_COPY[l].financeTitle);
    });
  }
});
