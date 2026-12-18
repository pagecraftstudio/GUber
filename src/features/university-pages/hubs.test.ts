import { describe, expect, it } from 'vitest';
import { buildHubCopy } from './copy';
import { universityHubs } from './hubs';
import type { RouteListItem } from '@/features/route-pages/schema';

const item = (o: Partial<RouteListItem>): RouteListItem => ({
  slug: 'fayoum-to-galala-university', origin_name: 'Fayoum', destination_name: 'Galala University', origin_ar: 'الفيوم', origin_en: 'Fayoum',
  destination_ar: 'جامعة الجلالة', destination_en: 'Galala University', company_count: 2, next_departure: '2026-12-20T05:00:00Z',
  destination_slug: 'galala-university', destination_kind: 'university', ...o,
});

describe('universityHubs', () => {
  it('groups routes by university and skips cities and unresolved ends', () => {
    const hubs = universityHubs([
      item({}), item({ slug: 'cairo-to-galala-university', origin_ar: 'القاهرة', origin_en: 'Cairo', company_count: 1 }),
      item({ slug: 'fayoum-to-cairo', destination_kind: 'city', destination_slug: 'cairo' }),
      item({ slug: 'x-to-galala-university', origin_ar: null, origin_en: null }),
    ]);
    expect(hubs).toHaveLength(1);
    expect(hubs[0]!.origins.map((o) => o.en)).toEqual(['Fayoum', 'Cairo']);
  });
  it('is empty without a university route (no hub, no page)', () => { expect(universityHubs([item({ destination_kind: 'city' })])).toEqual([]); });
});

describe('buildHubCopy', () => {
  const hub = universityHubs([item({}), item({ slug: 'cairo-to-galala-university', origin_ar: 'القاهرة', origin_en: 'Cairo' })])[0]!;
  it('english copy names the university and every origin, and keeps the operator disclaimer', () => {
    const c = buildHubCopy(hub, 'en');
    expect(c.h1).toBe('Bus to Galala University');
    expect(c.answer).toContain('Fayoum and Cairo');
    expect(c.answer).toContain('not the bus operator');
    expect(c.rows.map((r) => r.routeSlug)).toEqual(['fayoum-to-galala-university', 'cairo-to-galala-university']);
  });
  it('arabic copy uses the arabic names only', () => {
    const c = buildHubCopy(hub, 'ar');
    expect(c.h1).toBe('باص إلى جامعة الجلالة');
    expect(c.title).not.toMatch(/Galala/);
  });
});

describe('hub copy without routes', () => {
  it('says there is none yet and lists no rows', () => {
    const c = buildHubCopy({ slug: 'x-university', ar: 'جامعة س', en: 'X University', origins: [] }, 'en');
    expect(c.rows).toEqual([]);
    expect(c.answer).toMatch(/No trips to X University/);
  });
});
