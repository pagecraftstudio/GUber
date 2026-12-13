import { describe, expect, it } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { HomeIntro } from './HomeIntro';

describe('HomeIntro', () => {
  it('renders exactly one h1 (the first language) for crawlers', () => {
    const html = renderToStaticMarkup(<HomeIntro first="ar" />);
    expect((html.match(/<h1\b/g) ?? []).length).toBe(1);
    expect(html.indexOf('<h1')).toBeLessThan(html.indexOf('lang="en"'));
  });
});
