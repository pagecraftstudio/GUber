import { describe, expect, it, vi } from 'vitest';
vi.mock('server-only', () => ({}));
vi.mock('next/cache', () => ({ unstable_cache: <T,>(f: T) => f }));
import { parseCoverage } from './coverage';

const ok = { company_name: 'Co', company_slug: 'co-1', origin_name: 'Fayoum', destination_name: 'Cairo', lowest_price: '40.00', currency: 'EGP' };

describe('parseCoverage', () => {
  it('keeps valid rows and strips unlisted columns', () => {
    const [r] = parseCoverage([{ ...ok, company_id: 'secret', trip_id: 'x' }]);
    expect(r).toEqual(ok);
  });
  it('drops malformed rows (bad slug, missing price) and non-arrays', () => {
    expect(parseCoverage([{ ...ok, company_slug: '../x' }, { ...ok, lowest_price: undefined }, ok])).toHaveLength(1);
    expect(parseCoverage(null)).toEqual([]);
    expect(parseCoverage({ error: 1 })).toEqual([]);
  });
});
