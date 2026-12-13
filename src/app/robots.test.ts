import { describe, expect, it, vi } from 'vitest';

vi.mock('server-only', () => ({}));
import { platformRobots } from './robots';
import { platformSitemap } from './sitemap';

const sub = { TENANT_MODE: 'subdomain', PLATFORM_DOMAIN: 'masarbus.com', NEXT_PUBLIC_SITE_URL: 'https://www.masarbus.com' };

describe('platform robots and sitemap', () => {
  it('path mode (preview) blocks everything and lists nothing', () => {
    expect(platformRobots({})).toEqual({ rules: { userAgent: '*', disallow: '/' } });
    expect(platformSitemap({})).toEqual([]);
  });
  it('subdomain mode allows the marketplace, blocks the app areas, points to the sitemap', () => {
    const r = platformRobots(sub);
    const rule = r.rules as { userAgent: string[]; allow: string; disallow: string[] };
    expect(rule.userAgent).toEqual(expect.arrayContaining(['*', 'GPTBot', 'ClaudeBot', 'PerplexityBot']));
    expect(rule.allow).toBe('/');
    expect(rule.disallow).toEqual(expect.arrayContaining(['/dashboard', '/admin', '/driver', '/api/']));
    expect(r.sitemap).toMatch(/^https:\/\/[^/]+\/sitemap\.xml$/);
    expect(platformSitemap(sub).map((u) => u.url).every((u) => u.startsWith('https://'))).toBe(true);
  });
  it('lists both home languages, each pointing at the other (reciprocal hreflang)', () => {
    const [ar, en] = platformSitemap(sub);
    expect([ar!.url, en!.url]).toEqual(['https://www.masarbus.com', 'https://www.masarbus.com/en']);
    expect(ar!.alternates).toEqual(en!.alternates);
    expect(ar!.alternates?.languages).toEqual({ 'ar-EG': ar!.url, en: en!.url, 'x-default': ar!.url });
  });
});
