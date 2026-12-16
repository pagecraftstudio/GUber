import { describe, expect, it, vi } from 'vitest';
vi.mock('server-only', () => ({}));
vi.mock('next/cache', () => ({ unstable_cache: <T,>(f: T) => f }));
import { logoUrl, parseCoverage } from './coverage';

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
  it('keeps a valid logo path, drops a bad one without losing the row', () => {
    expect(parseCoverage([{ ...ok, logo_path: 'c1/logo.png' }])[0]?.logo_path).toBe('c1/logo.png');
    const [r] = parseCoverage([{ ...ok, logo_path: '../etc/passwd' }]);
    expect(r?.company_slug).toBe('co-1');
    expect(r?.logo_path).toBeNull();
  });
});

describe('logoUrl', () => {
  it('builds a public-bucket URL, encoding each segment', () => {
    expect(logoUrl('https://x.supabase.co/', 'c1/my logo.png')).toBe('https://x.supabase.co/storage/v1/object/public/company-public/c1/my%20logo.png');
    expect(logoUrl('https://x.supabase.co', null)).toBeNull();
  });
});
