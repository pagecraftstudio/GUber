// Staff Google sign-in switch (0099 + /dashboard/account) in a real browser: production build, local PostgreSQL + PostgREST, GoTrue STUB.
// The Google redirect itself cannot run against the stub; the /auth/confirm gate is covered by route.test.ts.
// Run: SKIP_BUILD=1 bash tests/e2e/run-e2e.sh staff-google.mjs 0
import * as L from './lib.mjs';
const { check, sleep, text, waitText, clickText, typeInto, sql, T } = L;
const PW = 'Passw0rd!x', A = T(101);
const email = 'sg-owner@e2e.test';
await fetch(L.STUB + '/auth/v1/signup', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ email, password: PW, data: { full_name: 'SG Owner', phone: '01077770001' } }) });
await L.confirmEmail(email);
const uid = sql(`select id from auth.users where email = '${email}'`);
sql(`insert into company_users (company_id, user_id, role_id) select '${A}', '${uid}', r.id from roles r where r.key = 'owner'`);
const flag = () => sql(`select coalesce((select google_enabled::text from staff_sign_in_methods where user_id = '${uid}'), 'none')`);
const audits = (a) => Number(sql(`select count(*) from audit_logs where entity_id = '${uid}' and action = '${a}'`));

const browser = await L.launch();
const p = await L.newPage(browser);
await p.goto(L.BASE + '/company/login', { waitUntil: 'domcontentloaded', timeout: 60000 });
check('operator login offers "Continue with Google"', /Continue with Google/.test(await text(p)));
await p.goto(L.BASE + '/company/login?error=google_not_allowed', { waitUntil: 'domcontentloaded' });
check('operator login explains a refused Google sign-in', /not turned on for this account/.test(await text(p)));
await typeInto(p, 'input[name=email]', email); await typeInto(p, 'input[name=password]', PW);
await clickText(p, 'Sign in', { sel: 'button[type=submit]' }); await sleep(3500);

await p.goto(L.BASE + '/dashboard/account', { waitUntil: 'domcontentloaded', timeout: 60000 }); await waitText(p, /Google sign-in is off/, 15000);
check('account page: starts off, no row stored', flag() === 'none');
await clickText(p, 'Turn on', { sel: 'button' }); await waitText(p, /Google sign-in is on/, 10000);
check('turning on stores the flag and writes one audit row', flag() === 'true' && audits('auth.google_enabled') === 1, flag());
await p.reload({ waitUntil: 'domcontentloaded' }); await waitText(p, /Google sign-in is on/, 15000);
check('the choice survives a reload', true);
await clickText(p, 'Turn off', { sel: 'button' }); await waitText(p, /Google sign-in is off/, 10000);
check('turning off stores the flag and writes one audit row', flag() === 'false' && audits('auth.google_disabled') === 1, flag());

await browser.close();
process.exit(L.summary() ? 0 : 1);
