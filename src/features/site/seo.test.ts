import { describe, expect, it } from 'vitest';
import { plainText, shareImage, siteJsonLd } from './seo';
import { mediaSize } from './text';
import { jsonLdScript } from '@/lib/seo/home';
import type { PublicSite } from './schema';

const faq = { type: 'faq', content: { items: [{ question: { en: 'Refund?', ar: 'استرداد؟' }, answer: { en: 'Yes, **within 24h**. See [policy](https://a.example/p).', ar: 'أيوه' } }, { question: { en: '' }, answer: { en: 'orphan answer' } }] } };
const site = (over: Partial<PublicSite['site']['settings']> = {}, sections: unknown[] = [faq]): PublicSite => ({
  company: { name: 'Acme', slug: 'acme-bus' }, version: 1, published_at: '2026-12-01T10:00:00Z',
  site: { schema_version: 1, media: { L: { path: 'c/logo.png', width: 64, height: 32, mime: 'image/png' }, S: { path: 'c/x.svg', mime: 'image/svg+xml' } },
    settings: { site_title: { en: 'Acme Bus', ar: 'أكمي' }, logo_media_id: 'L', contact_phone: '+20100', contact_email: 'a@acme.example', social_links: { facebook: 'https://facebook.com/acme', x: 'javascript:alert(1)', http: 'http://insecure.example' }, ...over },
    pages: [{ slug: 'faq', title: { en: 'FAQ' }, is_home: false, sections: sections as never }] },
} as PublicSite);
const base = { supabaseUrl: 'https://x.supabase.co', homeUrl: 'https://acme-bus.masarbus.com/', pageUrl: 'https://acme-bus.masarbus.com/faq' };
const graph = (d: PublicSite, slug: string | null = 'faq', locale: 'ar' | 'en' = 'en') => (siteJsonLd({ data: d, page: d.site.pages[0], pageSlug: slug, locale, ...base }) as { '@graph': Record<string, unknown>[] })['@graph'];

describe('company site JSON-LD', () => {
  it('Organization carries only published facts; sameAs keeps https links only', () => {
    const o = graph(site())[0]!;
    expect(o).toMatchObject({ '@type': 'Organization', name: 'Acme Bus', url: base.homeUrl, logo: 'https://x.supabase.co/storage/v1/object/public/company-public/c/logo.png', sameAs: ['https://facebook.com/acme'] });
    expect(o).toMatchObject({ contactPoint: { telephone: '+20100', email: 'a@acme.example' } });
  });
  it('FAQPage lists exactly the visible Q&A in the page language, as plain text, and skips an entry with no question', () => {
    const f = graph(site()).find((n) => n['@type'] === 'FAQPage') as { mainEntity: { name: string; acceptedAnswer: { text: string } }[] };
    expect(f.mainEntity).toHaveLength(1);
    expect(f.mainEntity[0]).toMatchObject({ name: 'Refund?', acceptedAnswer: { text: 'Yes, within 24h. See policy.' } });
    expect(graph(site(), 'faq', 'ar').find((n) => n['@type'] === 'FAQPage')).toMatchObject({ mainEntity: [{ name: 'استرداد؟', acceptedAnswer: { text: 'أيوه' } }] });
  });
  it('no FAQPage without a FAQ section; breadcrumb only on inner pages', () => {
    expect(graph(site({}, []), 'faq').map((n) => n['@type'])).toEqual(['Organization', 'BreadcrumbList']);
    expect(graph(site({}, []), null).map((n) => n['@type'])).toEqual(['Organization']);
  });
  it('a company name cannot break out of the script tag', () => {
    const out = jsonLdScript(siteJsonLd({ data: site({ site_title: { en: '</script><img onerror=1>' } }), page: undefined, pageSlug: null, locale: 'en', ...base }));
    expect(out).not.toContain('<');
    expect(JSON.parse(out)['@graph'][0].name).toBe('</script><img onerror=1>');
  });
});

describe('helpers', () => {
  it('plainText strips markup', () => { expect(plainText('**a** b\n\n- x\n- y')).toBe('a b\nx; y'); });
  it('shareImage prefers the hero, falls back to the logo, never an SVG', () => {
    const d = site({}, [{ type: 'hero', content: { image_media_id: 'S' } }]);
    expect(shareImage(d, d.site.pages[0], 'https://x.supabase.co')?.url).toMatch(/logo\.png$/);
  });
  it('mediaSize returns the box only when both sides are known', () => {
    expect(mediaSize({ path: 'a', width: 10, height: 5 })).toEqual({ width: 10, height: 5 });
    expect(mediaSize({ path: 'a', width: 10 })).toEqual({});
    expect(mediaSize(undefined)).toEqual({});
  });
});

describe('fallbackDescription', () => {
  const page = (sections: unknown[]) => ({ sections }) as never;
  it('uses the hero subtitle, else the first about text, trimmed to 160 characters', async () => {
    const { fallbackDescription } = await import('./seo');
    expect(fallbackDescription(page([{ id: 'a', type: 'hero', content: { title: { ar: 'T' }, subtitle: { ar: 'Buses to campus' } } }]), 'ar')).toBe('Buses to campus');
    expect(fallbackDescription(page([{ id: 'b', type: 'about', content: { title: { ar: 'A' }, body: { ar: 'x'.repeat(300) } } }]), 'ar')).toHaveLength(160);
    expect(fallbackDescription(page([]), 'ar')).toBeUndefined();
  });
});
