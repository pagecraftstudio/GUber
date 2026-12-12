/** SEO drift: reduce a page to the elements a deploy can silently break, and diff two reductions. Pure (no imports) so the CLI in scripts/seo/drift.mjs and the tests share it. */
export interface PageSnapshot {
  status: number;
  robotsHeader: string | null;
  title: string | null;
  description: string | null;
  canonical: string | null;
  robotsMeta: string | null;
  hreflang: string[];
  jsonLdTypes: string[];
  h1Count: number;
}

const attr = (tag: string, name: string): string | null => new RegExp(`${name}\\s*=\\s*("([^"]*)"|'([^']*)')`, 'i').exec(tag)?.slice(2, 4).find((v) => v !== undefined) ?? null;
const tags = (html: string, name: string): string[] => html.match(new RegExp(`<${name}\\b[^>]*>`, 'gi')) ?? [];
const decode = (s: string): string => s.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#x27;|&#39;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>');

function ldTypes(html: string): string[] {
  const out: string[] = [];
  const walk = (n: unknown): void => {
    if (Array.isArray(n)) n.forEach(walk);
    else if (n && typeof n === 'object') {
      const o = n as Record<string, unknown>;
      for (const t of ([] as unknown[]).concat(o['@type'] ?? [])) if (typeof t === 'string') out.push(t);
      Object.values(o).forEach(walk);
    }
  };
  for (const m of html.matchAll(/<script[^>]*type\s*=\s*["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi)) {
    try { walk(JSON.parse(m[1]!)); } catch { out.push('INVALID_JSON'); }
  }
  return out.sort();
}

export function snapshot(status: number, html: string, robotsHeader: string | null = null): PageSnapshot {
  const metas = tags(html, 'meta'), links = tags(html, 'link');
  const meta = (n: string) => { const t = metas.find((m) => attr(m, 'name')?.toLowerCase() === n); return t ? decode(attr(t, 'content') ?? '') : null; };
  const title = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(html)?.[1];
  return {
    status, robotsHeader,
    title: title === undefined ? null : decode(title.trim()),
    description: meta('description'), robotsMeta: meta('robots'),
    canonical: (() => { const l = links.find((x) => attr(x, 'rel')?.toLowerCase() === 'canonical'); return l ? attr(l, 'href') : null; })(),
    hreflang: links.filter((x) => attr(x, 'rel')?.toLowerCase() === 'alternate' && attr(x, 'hreflang')).map((x) => `${attr(x, 'hreflang')}=${attr(x, 'href')}`).sort(),
    jsonLdTypes: ldTypes(html),
    h1Count: (html.match(/<h1\b/gi) ?? []).length,
  };
}

/** Differences between a stored baseline and the current snapshot, one readable line each. */
export function diffSnapshots(base: Record<string, PageSnapshot>, now: Record<string, PageSnapshot>): string[] {
  const out: string[] = [];
  for (const url of Object.keys(base)) {
    const a = base[url]!, b = now[url];
    if (!b) { out.push(`${url}: missing from the current run`); continue; }
    for (const k of Object.keys(a) as (keyof PageSnapshot)[]) {
      const x = JSON.stringify(a[k]), y = JSON.stringify(b[k]);
      if (x !== y) out.push(`${url}: ${k} ${x} -> ${y}`);
    }
  }
  for (const url of Object.keys(now)) if (!base[url]) out.push(`${url}: not in the baseline (run with --update to add it)`);
  return out;
}
