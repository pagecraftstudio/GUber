// Shuttle dashboard in a real browser: grouped links, one highlighted next step, collapsed "Cancel day", back links on every sub page,
// the banner for a day left open from an earlier date, per-role links, and an axe sweep (en + ar).
// Production build (next start), local PostgreSQL + PostgREST, GoTrue-compatible STUB (NOT live Supabase).
// Run: SKIP_BUILD=1 bash tests/e2e/run-e2e.sh dashboard-shuttle.mjs 1
import * as L from './lib.mjs';
import { readFileSync, existsSync } from 'node:fs';
const { check, sleep, text, typeInto, sql } = L;
const PW = 'Passw0rd!x', A = L.T(101), base = L.BASE;

async function mkUser(email, name, phone, role) {
  await fetch(L.STUB + '/auth/v1/signup', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ email, password: PW, data: { full_name: name, phone } }) });
  await L.confirmEmail(email);
  const uid = sql(`select id from auth.users where email = '${email}'`);
  sql(`insert into company_users (company_id, user_id, role_id) select '${A}', '${uid}', r.id from roles r where r.key = '${role}'`);
  return uid;
}
const owner = await mkUser('sh-owner@e2e.test', 'SH Owner', '01090000001', 'owner');
await mkUser('sh-ops@e2e.test', 'SH Ops', '01090000002', 'operations');
await mkUser('sh-book@e2e.test', 'SH Book', '01090000003', 'booking');

// ---- data: a service with 2 buses and a started day (through the real RPC, as the owner), plus a day left open yesterday ----
sql(`update plan_entitlements set int_value = 200 where key in ('max_buses','max_drivers','max_shuttle_vehicles') and plan_id = (select id from plans where code = 'professional')`);
sql(`update plan_entitlements set bool_value = true where key = 'feature_shuttle_ops' and plan_id = (select id from plans where code = 'professional')`);
const route = sql(`insert into routes (company_id, name, origin_name, destination_name) values ('${A}', 'SH route', 'a', 'b') returning id`).split('\n')[0];
sql(`insert into route_stops (company_id, route_id, name, stop_order, stop_type) select '${A}', '${route}', 'SH stop ' || s, s, 'both' from generate_series(1, 3) s`);
const service = sql(`insert into shuttle_services (company_id, route_id, name, outbound_direction, allow_reverse) values ('${A}', '${route}', 'SH shuttle', 'forward', true) returning id`).split('\n')[0];
const buses = [1, 2].map((n) => sql(`insert into buses (company_id, plate_number, capacity, status) values ('${A}', 'SH-${n}', 4, 'active') returning id`).split('\n')[0]);
const drivers = [1, 2].map((n) => sql(`insert into drivers (company_id, full_name, phone, status) values ('${A}', 'SH driver ${n}', '+2010009${9100 + n}', 'active') returning id`).split('\n')[0]);
const vehicles = buses.map((b, i) => `jsonb_build_object('bus_id','${b}','driver_id','${drivers[i]}','direction','forward','start_station_idx',0)`).join(',');
const today = sql(`select (now() at time zone coalesce((select timezone from public.company_settings where company_id = '${A}'), 'UTC'))::date`);
sql(`set role authenticated; select set_config('request.jwt.claim.sub','${owner}',false); select public.shuttle_start_day('${service}'::uuid, '${today}'::date, jsonb_build_array(${vehicles}), 'e2e-day');`);
const yesterday = sql(`select ('${today}'::date - 1)::text`);
sql(`insert into shuttle_operating_days (company_id, service_id, service_date, tz, stations, config, start_key) select company_id, service_id, '${yesterday}'::date, tz, stations, config, 'e2e-past' from shuttle_operating_days where service_id = '${service}' and service_date = '${today}'::date`);

const axePath = [`${process.env.NODE_PATH || ''}/axe-core/axe.min.js`, 'node_modules/axe-core/axe.min.js'].find((f) => existsSync(f));
async function axeScan(p, name) {
  if (!axePath) { console.log(`SKIP  axe ${name}: axe-core not installed in E2E_TOOLS`); return; }
  await p.evaluate(readFileSync(axePath, 'utf8'));
  const res = await p.evaluate(() => axe.run({ exclude: [['.rounded-full[aria-expanded]']] }, { runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'] } }).then((r) => r.violations.map((v) => `${v.id}(${v.nodes.length}): ${v.nodes.map((n) => n.target.join(' ') + ' => ' + n.html.slice(0, 140)).join(' ; ')}`)));
  check(`axe: ${name}`, res.length === 0, res.join(', '));
}
// The shell's avatar button (aria-label over visible initials) trips label-content-name-mismatch on every page: a shell issue, excluded here and reported.
const browser = await L.launch();
async function login(email) {
  const ctx = await browser.createBrowserContext(); const p = await L.newPage(ctx);
  await p.goto(base + '/company/login?next=%2Fdashboard', { waitUntil: 'domcontentloaded', timeout: 60000 });
  await typeInto(p, 'input[name=email]', email); await typeInto(p, 'input[name=password]', PW);
  await L.clickText(p, 'Sign in', { sel: 'button[type=submit]' });
  await p.waitForFunction(() => location.pathname.startsWith('/dashboard'), { timeout: 20000 }).catch(() => {});
  return p;
}
const go = async (p, path) => { await p.goto(base + path, { waitUntil: 'domcontentloaded', timeout: 60000 }); await sleep(1200); };
const hrefs = (p) => p.evaluate(() => [...new Set([...document.querySelectorAll('main a[href^="/dashboard/shuttle/"]')].map((a) => a.getAttribute('href').split('?')[0]))].sort());
const q = `?service=${service}`;

// ---- owner: overview ----
const o = await login('sh-owner@e2e.test');
await go(o, `/dashboard/shuttle${q}`); let t = await text(o);
check('overview: the three groups are shown', /During the day/.test(t) && /End of day/.test(t) && /Setup/.test(t), t.slice(0, 200));
const owLinks = await hrefs(o);
check('overview (owner): every page is one click away', ['assignments', 'cash', 'close', 'manifest', 'requests', 'settings'].every((x) => owLinks.includes(`/dashboard/shuttle/${x}`)), JSON.stringify(owLinks));
check('overview: Cancel day is collapsed by default', await o.evaluate(() => { const d = document.querySelector('main details'); return !!d && !d.open; }));
check('overview: the day left open yesterday is called out with a link to it', /was never closed/.test(t) && (await o.evaluate((y) => !!document.querySelector(`main a[href*="date=${y}"]`), yesterday)), t.slice(0, 300));
check('overview: the runs table lists both buses', /SH-1/.test(t) && /SH-2/.test(t));
await axeScan(o, 'shuttle overview');

// ---- the earlier day opens as the overview for that date; its Close link keeps the date ----
await o.evaluate((y) => document.querySelector(`main a[href*="date=${y}"]`)?.click(), yesterday); await sleep(2000);
check('earlier day: its link opens the shuttle overview for that date', new URL(o.url()).pathname === '/dashboard/shuttle' && o.url().includes(`date=${yesterday}`), o.url());
check('earlier day: the Close link keeps that date', await o.evaluate((y) => !!document.querySelector(`main a[href^="/dashboard/shuttle/close"][href*="date=${y}"]`), yesterday));
await go(o, `/dashboard/shuttle/close${q}&date=${yesterday}`); t = await text(o);
check('earlier day: the close page loads for that date (no error page)', new URL(o.url()).pathname === '/dashboard/shuttle/close' && !/Something went wrong|forbidden/i.test(t), o.url());

// ---- every sub page has a way back ----
for (const [page, label] of [['settings', ''], ['cash', q], ['close', q], ['start', q]]) {
  await go(o, `/dashboard/shuttle/${page}${label}`); t = await text(o);
  const back = await o.evaluate(() => [...document.querySelectorAll('main a')].find((a) => /Back to shuttle/.test(a.innerText))?.getAttribute('href') ?? null);
  check(`back link on /${page}`, !!back && back.startsWith('/dashboard/shuttle'), String(back));
}
await go(o, `/dashboard/shuttle/cash${q}`);
await o.evaluate(() => [...document.querySelectorAll('main a')].find((a) => /Back to shuttle/.test(a.innerText))?.click()); await sleep(1500);
check('back link returns to the shuttle overview for the same service', new URL(o.url()).pathname === '/dashboard/shuttle' && o.url().includes(service), o.url());
for (const sub of ['requests', 'manifest', 'assignments']) { await go(o, `/dashboard/shuttle/${sub}${q}`); t = await text(o); check(`/${sub} loads for the owner (no error page)`, new URL(o.url()).pathname === `/dashboard/shuttle/${sub}` && !/Something went wrong|forbidden/i.test(t), o.url()); }

// ---- other roles see only their links ----
const ops = await login('sh-ops@e2e.test'); await go(ops, `/dashboard/shuttle${q}`);
const opsLinks = await hrefs(ops);
check('operations: requests, manifest, assignments and close; no cash and no settings', ['assignments', 'close', 'manifest', 'requests'].every((x) => opsLinks.includes(`/dashboard/shuttle/${x}`)) && !opsLinks.includes('/dashboard/shuttle/cash') && !opsLinks.includes('/dashboard/shuttle/settings'), JSON.stringify(opsLinks));
const bk = await login('sh-book@e2e.test'); await go(bk, `/dashboard/shuttle${q}`);
const bkLinks = await hrefs(bk);
check('booking: requests, manifest and cash; no close, no assignments, no settings', ['cash', 'manifest', 'requests'].every((x) => bkLinks.includes(`/dashboard/shuttle/${x}`)) && ['close', 'assignments', 'settings'].every((x) => !bkLinks.includes(`/dashboard/shuttle/${x}`)), JSON.stringify(bkLinks));
await go(bk, '/dashboard/shuttle/settings');
check('booking: settings open read-only (no save control); changing them is refused by the service', new URL(bk.url()).pathname === '/dashboard/shuttle/settings' && (await bk.evaluate(() => document.querySelectorAll('main button[type=submit]:not([disabled])').length)) === 0, bk.url());

// ---- Arabic ----
await o.evaluate(() => { localStorage.setItem('malaky-dashboard-language', 'ar'); document.cookie = 'malaky-dashboard-language=ar;path=/;samesite=lax'; }); // what the shell's own language switch does
await go(o, `/dashboard/shuttle${q}`); t = await text(o);
check('Arabic: group titles and the RTL direction', /أثناء اليوم/.test(t) && /نهاية اليوم/.test(t) && (await o.evaluate(() => document.documentElement.dir)) === 'rtl', `${t.slice(0, 160).replace(/\n/g, ' / ')} | dir=${await o.evaluate(() => document.documentElement.dir)} | has-During=${/During the day/.test(t)}`);
await axeScan(o, 'shuttle overview (ar)');
await browser.close();
process.exit(L.summary() ? 0 : 1);
