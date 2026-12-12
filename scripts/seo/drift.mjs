#!/usr/bin/env node
// SEO drift check. `node scripts/seo/drift.mjs [--update] [--base https://www.masarbus.com]`
// Fetches the key public pages, reduces each to title/description/canonical/robots/hreflang/JSON-LD types/H1 count and compares with scripts/seo/baseline.json.
// Run with --no-warnings (Node prints a harmless module-type notice for the shared .ts file). Exit 1 on any difference or when the baseline does not exist yet; `--update` writes the baseline (review the diff before committing it).
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { snapshot, diffSnapshots } from '../../src/lib/seo/drift.ts';

const args = process.argv.slice(2);
const base = (args.includes('--base') ? args[args.indexOf('--base') + 1] : 'https://www.masarbus.com').replace(/\/$/, '');
const file = new URL('./baseline.json', import.meta.url);
const get = async (path) => {
  const r = await fetch(base + path, { redirect: 'manual', headers: { 'user-agent': 'masar-seo-drift/1' } });
  return { r, text: await r.text() };
};

// Fixed pages, plus up to 3 route pages taken from the live sitemap (their slugs change, so they are not in the baseline; only their shape is checked below).
const fixed = ['/', '/en', '/partners', '/privacy'];
const result = {};
for (const p of fixed) { const { r, text } = await get(p); result[p] = snapshot(r.status, text, r.headers.get('x-robots-tag')); }
const robots = await get('/robots.txt'), sitemap = await get('/sitemap.xml');
result['/robots.txt'] = { status: robots.r.status, sitemapLine: /^sitemap:/im.test(robots.text), blocksAll: /^disallow:\s*\/\s*$/im.test(robots.text) };
const urls = [...sitemap.text.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
result['/sitemap.xml'] = { status: sitemap.r.status, hasHome: urls.some((u) => u.replace(/\/$/, '') === base), hasRoutes: urls.some((u) => u.includes('/routes/')) };

const problems = [];
for (const u of urls.filter((u) => u.includes('/routes/')).slice(0, 3)) {
  const path = u.replace(base, '');
  const { r, text } = await get(path);
  const s = snapshot(r.status, text);
  if (r.status !== 200 || !s.title || !s.canonical?.endsWith(path) || !s.jsonLdTypes.includes('Service')) problems.push(`${path}: route page looks broken (${JSON.stringify(s)})`);
}

if (args.includes('--update')) { writeFileSync(file, JSON.stringify(result, null, 2) + '\n'); console.log('baseline written'); process.exit(problems.length ? 1 : 0); }
if (!existsSync(file)) { console.log(JSON.stringify(result, null, 2)); console.error('No baseline yet: review the snapshot above and commit it with --update.'); process.exit(1); }
const diffs = diffSnapshots(JSON.parse(readFileSync(file, 'utf8')), result).concat(problems);
if (diffs.length) { console.error(diffs.join('\n')); process.exit(1); }
console.log('no SEO drift');
