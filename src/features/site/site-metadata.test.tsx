import { beforeEach, describe, expect, it, vi } from 'vitest';

vi.mock('server-only', () => ({}));
const site = vi.hoisted(() => ({ value: null as unknown }));
vi.mock('./data', () => ({ getPublicSite: async () => site.value }));
vi.mock('./trips-data', () => ({ getSiteTrips: vi.fn() }));
vi.mock('./plans-data', () => ({ getSitePlans: vi.fn() }));
vi.mock('./rating-data', () => ({ getSiteRating: vi.fn() }));
vi.mock('@/features/fast-trips/data', () => ({ getFastTrips: vi.fn() }));
vi.mock('@/lib/tenant/resolve', () => ({ resolveTenantBySlug: vi.fn() }));
vi.mock('@/lib/env', () => ({ getEnv: () => ({ NEXT_PUBLIC_SUPABASE_URL: 'https://x.supabase.co' }) }));
vi.mock('@/components/analytics/AnalyticsRoot', () => ({ AnalyticsRoot: () => null }));
vi.mock('./SiteView', () => ({ SiteView: () => null, findPage: (pages: { slug: string; is_home: boolean }[], s: string | null) => pages.find((p) => (s === null ? p.is_home : p.slug === s)) ?? null }));
vi.mock('./Sections', () => ({ needsTrips: () => false }));
vi.mock('./plans', () => ({ needsPlans: () => false }));

import { siteMetadata } from './render';

Object.assign(process.env, { TENANT_MODE: 'subdomain', PLATFORM_DOMAIN: 'masarbus.com', NEXT_PUBLIC_SITE_URL: 'https://www.masarbus.com' });
const mk = (title: { ar?: string; en?: string }) => ({
  company: { name: 'Co', slug: 'acme-bus' },
  site: { settings: { site_title: title, meta_description: null }, pages: [{ slug: 'home', is_home: true, title: null, seo_title: null, seo_description: null, sections: [] }] },
});

describe('tenant site language URLs', () => {
  beforeEach(() => { site.value = mk({ ar: 'شركة', en: 'Company' }); });

  it('Arabic (default) is the plain URL, English is ?lang=en, each its own canonical, hreflang on both', async () => {
    const ar = await siteMetadata('acme-bus', null, {});
    const en = await siteMetadata('acme-bus', null, { lang: 'en' });
    expect(ar.alternates?.canonical).toBe('https://acme-bus.masarbus.com/');
    expect(en.alternates?.canonical).toBe('https://acme-bus.masarbus.com/?lang=en');
    expect(ar.alternates?.languages).toEqual(en.alternates?.languages);
    expect(ar.alternates?.languages).toEqual({ ar: 'https://acme-bus.masarbus.com/', en: 'https://acme-bus.masarbus.com/?lang=en', 'x-default': 'https://acme-bus.masarbus.com/' });
    expect(en.title).toEqual({ absolute: 'Company' });
  });
  it('a site with no English text does not create an English duplicate', async () => {
    site.value = mk({ ar: 'شركة' });
    const en = await siteMetadata('acme-bus', null, { lang: 'en' });
    expect(en.alternates?.canonical).toBe('https://acme-bus.masarbus.com/');
    expect(en.alternates?.languages).toBeUndefined();
  });
  it('unknown site stays noindex', async () => {
    site.value = null;
    expect((await siteMetadata('x', null, {})).robots).toEqual({ index: false, follow: false });
  });
});

describe('tenant link previews', () => {
  it('Open Graph and Twitter use the company title, canonical and the hero picture', async () => {
    const s = mk({ ar: 'شركة', en: 'Company' }) as unknown as { site: { media: unknown; settings: Record<string, unknown>; pages: { sections: unknown[] }[] } };
    s.site.media = { m1: { path: 'c/hero.jpg', width: 1200, height: 630, mime: 'image/jpeg' } };
    s.site.pages[0]!.sections = [{ type: 'hero', content: { image_media_id: 'm1' } }];
    site.value = s;
    const m = await siteMetadata('acme-bus', null, { lang: 'en' });
    expect(m.openGraph).toMatchObject({ url: 'https://acme-bus.masarbus.com/?lang=en', title: 'Company', locale: 'en_US', images: [{ url: 'https://x.supabase.co/storage/v1/object/public/company-public/c/hero.jpg', width: 1200, height: 630 }] });
    expect(m.twitter).toMatchObject({ card: 'summary_large_image' });
  });
  it('without a usable picture the card is a plain summary', async () => {
    site.value = mk({ ar: 'شركة', en: 'Company' });
    expect((await siteMetadata('acme-bus', null, {})).twitter).toMatchObject({ card: 'summary' });
  });
});
