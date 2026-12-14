// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { preferredLocale } from './preferred';

const env = (o: { saved?: string; lang?: string; ua?: string; webdriver?: boolean }) => {
  vi.stubGlobal('localStorage', { getItem: () => o.saved ?? null });
  vi.stubGlobal('navigator', { language: o.lang ?? 'en-US', userAgent: o.ua ?? 'Mozilla/5.0 Chrome', webdriver: o.webdriver ?? false });
};
afterEach(() => vi.unstubAllGlobals());

describe('preferredLocale', () => {
  it('saved choice wins over the browser language', () => { env({ saved: 'en', lang: 'ar-EG' }); expect(preferredLocale()).toBe('en'); });
  it('no saved choice: follows the browser language', () => {
    env({ lang: 'ar-EG' }); expect(preferredLocale()).toBe('ar');
    env({ lang: 'fr-FR' }); expect(preferredLocale()).toBe('en');
  });
  it('crawlers and automated browsers are never switched', () => {
    env({ ua: 'Googlebot/2.1' }); expect(preferredLocale()).toBeNull();
    env({ webdriver: true }); expect(preferredLocale()).toBeNull();
  });
});
