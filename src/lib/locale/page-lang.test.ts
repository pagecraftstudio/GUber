import { describe, expect, it } from 'vitest';
import { pageLang } from './page-lang';

describe('pageLang', () => {
  it('marks the Arabic public pages and the English tree', () => {
    for (const p of ['/', '/book', '/partners', '/routes/a-to-b']) expect(pageLang(p)).toBe('ar');
    for (const p of ['/en', '/en/book', '/en/partners']) expect(pageLang(p)).toBe('en');
  });
  it('leaves everything else to the layout default', () => {
    for (const p of ['/dashboard', '/login', '/endpoint', '/booking', '/s/acme']) expect(pageLang(p)).toBeNull();
  });
});
