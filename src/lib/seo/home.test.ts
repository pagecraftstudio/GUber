import { describe, expect, it } from 'vitest';
import { HOME_DESCRIPTION, HOME_TITLE, homeJsonLd, homeMetadata, jsonLdScript } from './home';

const env = { TENANT_MODE: 'subdomain', PLATFORM_DOMAIN: 'masarbus.com', NEXT_PUBLIC_SITE_URL: 'https://www.masarbus.com' };

describe('marketplace home SEO', () => {
  it('has a short bilingual title and a description in both languages', () => {
    expect(HOME_TITLE.length).toBeLessThanOrEqual(60);
    expect(HOME_DESCRIPTION).toMatch(/[A-Za-z]/);
    expect(HOME_DESCRIPTION).toMatch(/[؀-ۿ]/);
    expect(HOME_DESCRIPTION).not.toMatch(/Galala/i);
  });
  it('is indexable with a self canonical, Open Graph and Twitter card', () => {
    const m = homeMetadata(env);
    expect(String(m.metadataBase)).toBe('https://www.masarbus.com/');
    expect(m.alternates?.canonical).toBe('/');
    expect(m.robots).toEqual({ index: true, follow: true });
    expect(m.openGraph?.images).toEqual([expect.objectContaining({ url: '/brand/og/og-image-green.png', width: 1200, height: 630 })]);
    expect(m.twitter).toMatchObject({ card: 'summary_large_image' });
  });
  it('declares the Organization and WebSite on the configured origin, with no unsupported claims', () => {
    const g = (homeJsonLd(env) as { '@graph': Record<string, unknown>[] })['@graph'];
    expect(g.map((n) => n['@type'])).toEqual(['Organization', 'WebSite']);
    expect(g[0]).toMatchObject({ url: 'https://www.masarbus.com', areaServed: { name: 'Egypt' } });
    expect(JSON.stringify(g)).not.toMatch(/SearchAction|sameAs/);
  });
  it('escapes "<" so a string cannot close the script tag', () => {
    expect(jsonLdScript({ a: '</script><b>' })).not.toContain('<');
    expect(JSON.parse(jsonLdScript({ a: '</script>' }))).toEqual({ a: '</script>' });
  });
});
