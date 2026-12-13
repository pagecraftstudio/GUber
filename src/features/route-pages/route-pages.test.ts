import { describe, expect, it, vi } from 'vitest';
vi.mock('server-only', () => ({}));
import { buildRouteCopy, routeLang } from './copy';
import { isRouteSlug, parseRouteList, parseRouteTrips } from './schema';
import { platformSitemap } from '@/app/sitemap';

const NAMES = { origin_ar: null, origin_en: null, destination_ar: null, destination_en: null };
const BI = { origin_ar: 'الفيوم', origin_en: 'Fayoum', destination_ar: 'القاهرة', destination_en: 'Cairo' };
/** Route list rows also carry the destination place (0109). */
const LIST = { destination_slug: null, destination_kind: null };
const trip = (over: Record<string, unknown> = {}) => ({ route_slug: 'fayoum-to-cairo', ...NAMES, company_name: 'Acme Bus', company_slug: 'acme-bus', origin_name: 'Fayoum', destination_name: 'Cairo', departure_at: '2026-12-14T06:00:00Z', timezone: 'Africa/Cairo', price: '40.00', currency: 'EGP', ...over });
const P = (...rows: Record<string, unknown>[]) => parseRouteTrips(rows);
const words = (s: string) => s.trim().split(/\s+/).length;

describe('route slug', () => {
  it('accepts a-z, digits, Arabic and requires "-to-"', () => {
    for (const s of ['fayoum-to-cairo', 'الفيوم-to-القاهره', 'nasr-city-to-giza']) expect(isRouteSlug(s)).toBe(true);
    for (const s of ['fayoum', 'a-to', '../x-to-y', 'a b-to-c', 'a--to-b', '-to-b', 'a-to-b-', 'x'.repeat(201) + '-to-y', "a'-to-b", '<s>-to-b']) expect(isRouteSlug(s)).toBe(false);
  });
});

describe('route data allow-list', () => {
  it('strips unlisted columns, converts price, drops malformed rows and non-arrays', () => {
    const [t] = parseRouteTrips([trip({ trip_id: 'secret', seats: 3 }), trip({ company_slug: '../x' }), trip({ price: 'free' })]);
    expect(t).toEqual({ ...trip(), price: 40 });
    expect(parseRouteTrips([trip(), trip({ company_slug: '../x' })])).toHaveLength(1);
    expect(parseRouteTrips(null)).toEqual([]);
    expect(parseRouteList([{ slug: 'a-to-b', origin_name: 'A', destination_name: 'B', company_count: 2, next_departure: 'x', company_id: 'secret' }, { slug: 'bad', origin_name: 'A', destination_name: 'B', company_count: 1, next_departure: 'x' }])).toEqual([{ slug: 'a-to-b', origin_name: 'A', destination_name: 'B', ...NAMES, company_count: 2, next_departure: 'x', ...LIST }]);
  });
});

describe('route page copy', () => {
  it('language follows the script of the stored names', () => {
    expect(routeLang('Fayoum', 'Cairo')).toBe('en');
    expect(routeLang('الفيوم', 'Cairo')).toBe('ar');
  });
  it('English answer is 40-70 words, names the cities, price and next departure, and every claim comes from the trips', () => {
    const c = buildRouteCopy(P(trip(), trip({ company_name: 'Beta', company_slug: 'beta', price: '35.00', departure_at: '2026-12-14T08:00:00Z' })));
    expect(words(c.answer)).toBeGreaterThanOrEqual(40);
    expect(words(c.answer)).toBeLessThanOrEqual(70);
    expect(c.answer).toContain('Fayoum to Cairo');
    expect(c.answer).toContain('2 independent transport companies');
    expect(c.answer).toMatch(/EGP 35/);
    expect(c.rows).toHaveLength(2);
    expect(c.title).toBe('Bus from Fayoum to Cairo | MASAR');
  });
  it('Arabic page when names are Arabic', () => {
    const c = buildRouteCopy(P(trip({ origin_name: 'الفيوم', destination_name: 'القاهرة' })));
    expect(c.lang).toBe('ar');
    expect(c.h1).toBe('باص من الفيوم إلى القاهرة');
    expect(c.answer).toContain('شركة Acme Bus');
    expect(c.headers).toEqual(['الشركة', 'الموعد', 'السعر']);
  });
  it('mixed currencies: no "from" price is claimed', () => {
    const c = buildRouteCopy(P(trip(), trip({ currency: 'USD', price: '1.00' })));
    expect(c.answer).not.toMatch(/starting from/);
    expect(c.faq[0]!.a).not.toMatch(/start from/);
  });
});

describe('platform sitemap with routes', () => {
  const env = { TENANT_MODE: 'subdomain', PLATFORM_DOMAIN: 'masarbus.com', NEXT_PUBLIC_SITE_URL: 'https://www.masarbus.com' };
  it('adds one encoded URL per route with service; none in path mode', () => {
    const r = [{ slug: 'الفيوم-to-القاهره', origin_name: 'a', destination_name: 'b', ...NAMES, ...LIST, company_count: 1, next_departure: 'x' }];
    const urls = platformSitemap(env, r).map((u) => u.url);
    expect(urls).toContain(`https://www.masarbus.com/routes/${encodeURIComponent('الفيوم-to-القاهره')}`);
    expect(platformSitemap({}, r)).toEqual([]);
  });
  it('a route whose cities are known places is listed in both languages with hreflang alternates', () => {
    const r = [{ slug: 'fayoum-to-cairo', origin_name: 'a', destination_name: 'b', ...BI, ...LIST, company_count: 1, next_departure: 'x' }];
    const s = platformSitemap(env, r).filter((u) => u.url.includes('/routes/'));
    expect(s.map((u) => u.url)).toEqual(['https://www.masarbus.com/routes/fayoum-to-cairo', 'https://www.masarbus.com/en/routes/fayoum-to-cairo']);
    expect(s[0]!.alternates?.languages).toEqual({ 'ar-EG': s[0]!.url, en: s[1]!.url, 'x-default': s[0]!.url });
  });
});

describe('bilingual route copy', () => {
  it('known places: the URL language decides the page language and the spelling', () => {
    const t = P(trip(BI));
    const ar = buildRouteCopy(t, 'ar'), en = buildRouteCopy(t, 'en');
    expect(ar.lang).toBe('ar'); expect(ar.h1).toBe('باص من الفيوم إلى القاهرة');
    expect(en.lang).toBe('en'); expect(en.h1).toBe('Bus from Fayoum to Cairo');
  });
  it('unknown places keep the stored names and the script-based language whatever the URL says', () => {
    expect(buildRouteCopy(P(trip()), 'ar').h1).toBe('Bus from Fayoum to Cairo');
  });
});
