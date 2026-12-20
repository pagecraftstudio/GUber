import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { SiteView } from './SiteView';
import { navColors, readTheme } from './theme';
import { websiteSettingsUpdateSchema } from '@/features/website/schema';

const LOGO = '00000000-0000-4000-8000-000000000801';
const links = { home: () => '/', page: () => '/p', lang: () => '/?lang=ar' };
const view = (theme: Record<string, unknown>) => renderToStaticMarkup(
  <SiteView
    data={{ company: { name: 'Co', slug: 'co' }, version: 1, published_at: '2026-01-01T00:00:00Z', site: { schema_version: 1, settings: { site_title: { en: 'Co' }, logo_media_id: LOGO, theme }, pages: [{ slug: 'home', is_home: true, title: null, seo_title: null, seo_description: null, sections: [] }], media: { [LOGO]: { path: 'c/logo.png', mime: 'image/png', width: 200, height: 100 } } } } as never}
    page={{ slug: 'home', is_home: true, title: null, seo_title: null, seo_description: null, sections: [] } as never}
    pageSlug={null} locale="en" supabaseUrl="https://x.supabase.co" trips={[]} links={links} />,
);

describe('header look (0127)', () => {
  it('applies a readable bar and text colour pair and the logo height', () => {
    const html = view({ nav_bg: '#0f172a', nav_text: '#ffffff', logo_height: 64 });
    expect(html).toContain('background-color:#0f172a'); expect(html).toContain('color:#ffffff'); expect(html).toContain('height:64px');
  });
  it('ignores an unreadable pair, a lone colour, and a bad logo height', () => {
    for (const t of [{ nav_bg: '#ffffff', nav_text: '#eeeeee' }, { nav_bg: '#0f172a' }, { nav_text: '#ffffff' }]) expect(view(t)).not.toContain('background-color:');
    expect(view({ logo_height: 5000 })).toContain('height:32px');
  });
  it('old snapshots (no keys) render the platform header', () => { const html = view({}); expect(html).not.toContain('background-color:'); expect(html).toContain('height:32px'); });
  it('colours that are not hex never reach CSS', () => { expect(readTheme({ nav_bg: 'red;x:y', nav_text: '#fff' }).navBg).toBeNull(); expect(navColors({ navBg: null, navText: '#ffffff' })).toBeNull(); });
  it('settings schema: hex or null, logo height 24-96', () => {
    expect(websiteSettingsUpdateSchema.safeParse({ navBg: '#112233', navText: null, logoHeight: 48 }).success).toBe(true);
    expect(websiteSettingsUpdateSchema.safeParse({ navBg: 'red' }).success).toBe(false);
    expect(websiteSettingsUpdateSchema.safeParse({ logoHeight: 10 }).success).toBe(false);
  });
});
