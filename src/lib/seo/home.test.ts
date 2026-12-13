import { describe, expect, it } from 'vitest';
import { HOME_DESCRIPTION, HOME_TITLE, homeJsonLd, homeMetadata, jsonLdScript } from './home';

const env = { TENANT_MODE: 'subdomain', PLATFORM_DOMAIN: 'masarbus.com', NEXT_PUBLIC_SITE_URL: 'https://www.masarbus.com' };

describe('marketplace home SEO', () => {
  it('has a short title and a description in the page language, tied to no university', () => {
    for (const l of ['ar', 'en'] as const) {
      expect(HOME_TITLE[l].length).toBeLessThanOrEqual(60);
      expect(HOME_DESCRIPTION[l]).not.toMatch(/Galala|الجلالة/i);
    }
    expect(HOME_TITLE.ar).toMatch(/[؀-ۿ]/);
    expect(HOME_TITLE.en).not.toMatch(/[؀-ۿ]/);
    expect(HOME_DESCRIPTION.ar).toMatch(/[؀-ۿ]/);
    expect(HOME_DESCRIPTION.en).not.toMatch(/[؀-ۿ]/);
  });
  it('is indexable; each language is its own canonical with reciprocal hreflang', () => {
    const ar = homeMetadata(env, 'ar'), en = homeMetadata(env, 'en');
    expect(ar.alternates?.canonical).toBe('/');
    expect(en.alternates?.canonical).toBe('/en');
    expect(ar.alternates?.languages).toEqual(en.alternates?.languages);
    expect(ar.alternates?.languages).toEqual({ 'ar-EG': '/', en: '/en', 'x-default': '/' });
    expect(ar.robots).toEqual({ index: true, follow: true });
    expect((ar.openGraph as { locale: string }).locale).toBe('ar_EG');
    expect((en.openGraph as { locale: string }).locale).toBe('en_US');
    expect(ar.openGraph?.images).toEqual([expect.objectContaining({ url: '/brand/og/og-image-green.png', width: 1200, height: 630 })]);
    expect(en.twitter).toMatchObject({ card: 'summary_large_image' });
  });
  it('declares the Organization and WebSite on the configured origin, with no unsupported claims', () => {
    const g = (homeJsonLd(env, 'en') as { '@graph': Record<string, unknown>[] })['@graph'];
    expect(g.map((n) => n['@type'])).toEqual(['Organization', 'WebSite']);
    expect(g[0]).toMatchObject({ url: 'https://www.masarbus.com', areaServed: { name: 'Egypt' } });
    expect(JSON.stringify(g)).not.toMatch(/SearchAction|sameAs/);
  });
  it('escapes "<" so a string cannot close the script tag', () => {
    expect(jsonLdScript({ a: '</script><b>' })).not.toContain('<');
    expect(JSON.parse(jsonLdScript({ a: '</script>' }))).toEqual({ a: '</script>' });
  });
});

describe('sameAs from SAME_AS_URLS', () => {
  const graph = (e: Record<string, string>) => (homeJsonLd({ ...env, ...e }, 'en') as { '@graph': Record<string, unknown>[] })['@graph'][0]!;
  it('is left out when unset, and keeps only https URLs when set', () => {
    expect(graph({})).not.toHaveProperty('sameAs');
    expect(graph({ SAME_AS_URLS: ' https://www.linkedin.com/company/masar , http://insecure.test, javascript:alert(1), nonsense ,https://www.instagram.com/masar' }).sameAs)
      .toEqual(['https://www.linkedin.com/company/masar', 'https://www.instagram.com/masar']);
  });
});

describe('brand entity', () => {
  it('names the organization MasarBus Egypt and keeps MASAR as an alternate name', () => {
    const org = (homeJsonLd(env, 'ar') as { '@graph': Record<string, unknown>[] })['@graph'][0]!;
    expect(org.name).toBe('MasarBus Egypt');
    expect(org.parentOrganization).toEqual({ '@type': 'Organization', name: 'MALAKY Studio' });
    expect(org.alternateName).toEqual(expect.arrayContaining(['MASAR', 'مسار باص مصر']));
  });
});
