// Whole-site load test against a THROW-AWAY deployment (BASE). Usage: BASE=https://x.vercel.app node tests/load/site-load.mjs
import autocannon from 'autocannon';

const BASE = process.env.BASE;
if (!BASE || /masarbus\.com/.test(BASE)) throw new Error('BASE must be the throw-away site, never production');
const SLUG = process.env.SLUG || 'company-a';
const SECONDS = Number(process.env.SECONDS || 30);

const cases = [
  { name: 'marketplace home', path: () => '/' },
  { name: 'company site', path: () => `/s/${SLUG}` },
  { name: 'trip search, cached (same URL)', path: () => '/api/public/trips?limit=20' },
  { name: 'trip search, uncached (varied page)', path: () => `/api/public/trips?limit=20&offset=${Math.floor(Math.random() * 2000) * 20}` },
];

const run = (c, rate) => new Promise((resolve) => {
  const inst = autocannon({
    url: BASE, connections: 40, overallRate: rate, duration: SECONDS, timeout: 30,
    requests: [{ method: 'GET', setupRequest: (req) => ({ ...req, path: c.path() }) }],
  }, (_err, r) => resolve(r));
  autocannon.track(inst, { renderProgressBar: false, renderResultsTable: false });
});

console.log('case | target req/s | req/s | p50 ms | p97.5 ms | p99 ms | max ms | 2xx | non-2xx | errors/timeouts | status codes');
let bad = false;
for (const c of cases) for (const n of [5, 20, 50]) {
  const r = await run(c, n);
  const ok = r['2xx'], non = r.non2xx;
  if (non || r.errors || r.timeouts) bad = true;
  console.log([c.name, n, r.requests.average, r.latency.p50, r.latency.p97_5, r.latency.p99, r.latency.max, ok, non, `${r.errors}/${r.timeouts}`, JSON.stringify(Object.fromEntries(Object.entries(r.statusCodeStats).map(([k, v]) => [k, v.count])))].join(' | '));
}
process.exit(0 * Number(bad));
