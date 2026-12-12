import { describe, expect, it } from 'vitest';
import { diffSnapshots, snapshot } from './drift';

const html = `<html><head><title>MASAR &amp; co</title><meta name="description" content="Book seats"><meta name="robots" content="index, follow">
<link rel="canonical" href="https://x.test/"><link rel="alternate" hreflang="en" href="https://x.test/en"><link rel="alternate" hreflang="ar-EG" href="https://x.test/">
<script type="application/ld+json">{"@graph":[{"@type":"Organization"},{"@type":["WebSite","Thing"]}]}</script></head><body><h1>Hi</h1></body></html>`;

describe('seo drift snapshot', () => {
  it('extracts the SEO-critical elements', () => {
    expect(snapshot(200, html, null)).toEqual({ status: 200, robotsHeader: null, title: 'MASAR & co', description: 'Book seats', canonical: 'https://x.test/', robotsMeta: 'index, follow',
      hreflang: ['ar-EG=https://x.test/', 'en=https://x.test/en'], jsonLdTypes: ['Organization', 'Thing', 'WebSite'], h1Count: 1 });
  });
  it('invalid JSON-LD and a missing head are reported, not thrown', () => {
    const s = snapshot(200, '<script type="application/ld+json">{oops</script>');
    expect(s.jsonLdTypes).toEqual(['INVALID_JSON']);
    expect(s.title).toBeNull();
  });
  it('diff names each change and ignores equal pages', () => {
    const a = { '/': snapshot(200, html) };
    expect(diffSnapshots(a, { '/': snapshot(200, html) })).toEqual([]);
    const broken = snapshot(200, html.replace('index, follow', 'noindex').replace(/<link rel="canonical"[^>]*>/, ''));
    const d = diffSnapshots(a, { '/': broken });
    expect(d.some((l) => l.includes('robotsMeta'))).toBe(true);
    expect(d.some((l) => l.includes('canonical'))).toBe(true);
    expect(diffSnapshots(a, {})).toEqual(['/: missing from the current run']);
  });
});
