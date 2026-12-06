// Pay-first booking (0054): the hold page after booking, who can see the payment details, staff confirming payment, and the automatic
// cancel after the deadline. Real browser against the production build + local PostgreSQL/PostgREST + the GoTrue-compatible STUB.
// Run: EXTRA_SEED=tests/e2e/seed-portal.sql bash tests/e2e/run-e2e.sh booking-payment.mjs 0
import * as L from './lib.mjs';
const { check, sleep, text, waitText, clickText, typeInto, sql, sqlRow, snap, T } = L;
const PW = 'Passw0rd!x';
const COMPANY = T(101);

async function mk(email, name, phone) {
  await fetch(L.STUB + '/auth/v1/signup', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ email, password: PW, data: { full_name: name, phone } }) });
  await L.confirmEmail(email); return L.tokenFor(email, PW);
}
const uid = (email) => sql(`select id from auth.users where email = '${email}'`);
const seatsBooked = (trip) => Number(sql(`select seats_booked from trips where id = '${trip}'`));
const row = (ref) => sqlRow(`select id, status, payment_status, cancellation_reason, (payment_due_at is not null) as has_due, extract(epoch from (payment_due_at - now()))::int as due_in_s, (select count(*) from tickets t where t.booking_id = b.id and t.status <> 'void')::int as live_tickets from bookings b where reference = '${ref}'`);

// ---------- setup: the company requires prepayment and has payment details ----------
sql(`insert into company_payment_settings (company_id, require_prepayment, vodafone_cash_number, vodafone_cash_holder, instapay_address, instapay_holder, payment_whatsapp, payment_deadline_hours, note_en)
     values ('${COMPANY}', true, '01012340000', 'Company A Wallet', 'companya@instapay', 'Company A', '201012340000', 2, 'Use the booking reference as the transfer note.')
     on conflict (company_id) do update set require_prepayment = true, vodafone_cash_number = excluded.vodafone_cash_number, vodafone_cash_holder = excluded.vodafone_cash_holder,
       instapay_address = excluded.instapay_address, instapay_holder = excluded.instapay_holder, payment_whatsapp = excluded.payment_whatsapp, payment_deadline_hours = 2, note_en = excluded.note_en`);
const ownerTok = await mk('payowner@e2e.test', 'Pay Owner', '01090000001');
sql(`insert into company_users (company_id, user_id, role_id) select '${COMPANY}', '${uid('payowner@e2e.test')}', r.id from roles r where r.key = 'owner'`);
const eveTok = await mk('eve@e2e.test', 'Eve Student', '01090000002');
const frankTok = await mk('frank@e2e.test', 'Frank Other', '01090000003');

const browser = await L.launch();
const p = await L.newPage(browser);
// sign in as Eve through the real login dialog, then drive the booking page
await p.goto(L.BASE + '/login', { waitUntil: 'domcontentloaded' }); await waitText(p, /Sign In/i, 15000); await sleep(600);
await typeInto(p, 'dialog[open] input[type=email]', 'eve@e2e.test'); await typeInto(p, 'dialog[open] input[type=password]', PW);
await clickText(p, 'Sign In', { sel: 'button[type=submit]', scope: 'dialog[open]' }); await sleep(2500);

async function bookThroughWizard(trip, name, phone, seats = 1) {
  await p.goto(L.BASE + '/my-bookings/book/' + trip, { waitUntil: 'domcontentloaded' }); await waitText(p, /Book a seat/, 20000);
  if (seats > 1) await p.select('select', String(seats));
  await clickText(p, 'Continue', { sel: 'button[type=submit]' });
  await typeInto(p, 'input[autocomplete=name]', name); await typeInto(p, 'input[autocomplete=tel]', phone);
  await clickText(p, 'Continue', { sel: 'button[type=submit]' }); await waitText(p, /Confirm and reserve/, 10000);
  const invoice = await text(p);
  await clickText(p, 'Confirm and reserve', { sel: 'button' });
  await waitText(p, /Your seats are held|Your seat is booked|payment details yet/, 15000);
  return { invoice, page: await text(p) };
}

// ---------- 1. the hold page ----------
const before = seatsBooked(T(808));
const { invoice, page } = await bookThroughWizard(T(808), 'Eve Student', '01090000002');
const ref = (page.match(/MB-[A-Z0-9]{4,}/) || [])[0];
const b = ref ? row(ref) : null;
check('invoice: tells the student a payment deadline applies', /pay|deadline|hold/i.test(invoice), invoice.slice(0, 300));
check('hold page: seats are held and the reference is shown', /Your seats are held/.test(page) && !!ref, page.slice(0, 200));
check('hold page: countdown to the deadline is shown', /Time left/.test(page) && /\d{1,2}:\d{2}/.test(page), page.slice(0, 400));
check('hold page: amount to send and both payment methods are shown with the company note',
  /Amount to send/.test(page) && /EGP 25/.test(page) && /Vodafone Cash/.test(page) && page.includes('01012340000') && /InstaPay/.test(page) && page.includes('companya@instapay') && /transfer note/.test(page), page.slice(0, 600));
check('hold page: says the seat is confirmed only after the company confirms payment', /confirmed only after the company confirms/.test(page));
const waHref = await p.$eval('a[href*="wa.me"]', (a) => a.href).catch(() => '');
check('hold page: WhatsApp proof link goes to the company number with the reference in the message', waHref.startsWith('https://wa.me/201012340000') && decodeURIComponent(waHref).includes(ref || '??'), waHref.slice(0, 160));
check('db: booking is pending, unpaid, holds its seat, deadline ~2h away, and has no ticket yet',
  b?.status === 'pending' && b.payment_status !== 'paid' && b.has_due && b.due_in_s > 7000 && b.due_in_s <= 7200 && b.live_tickets === 0 && seatsBooked(T(808)) === before + 1, JSON.stringify(b));
await snap(p, 'payment-hold');

// ---------- 2. only the owner sees the numbers ----------
const own = await L.rpc(eveTok, 'my_booking_payment', { p_booking_id: b.id });
const other = await L.rpc(frankTok, 'my_booking_payment', { p_booking_id: b.id });
const anon = await fetch(`${L.STUB}/rest/v1/rpc/my_booking_payment`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ p_booking_id: b.id }) });
check('privacy: the owner gets the instructions', own.body?.instructions?.vodafone_cash_number === '01012340000');
check('privacy: another customer gets "booking not found", no numbers', other.body?.code === 'P0002' && !JSON.stringify(other.body).includes('01012340000'), JSON.stringify(other.body));
check('privacy: a signed-out caller gets nothing', anon.status >= 400 && !(await anon.text()).includes('01012340000'));

// ---------- 3. portal shows it as waiting for payment, not as a ticket ----------
await p.goto(L.BASE + '/my-bookings', { waitUntil: 'domcontentloaded' }); await waitText(p, /Saved passengers/, 15000); await clickText(p, 'All', { sel: 'button' }); await waitText(p, new RegExp(ref), 15000);
const cardPending = await p.evaluate((r) => { const c = [...document.querySelectorAll('li')].filter((d) => d.innerText.includes(r)).pop(); return c ? c.innerText.replace(/\n+/g, ' | ') : ''; }, ref);
check('portal: the pending booking has no "View ticket" button yet', cardPending.includes(ref) && !/View ticket/.test(cardPending), cardPending.slice(0, 300));

// ---------- 4. staff records the full payment -> confirmed, tickets issued, instructions gone ----------
const paid = await L.rpc(ownerTok, 'set_booking_amount_paid', { p_booking_id: b.id, p_amount: 25 });
const bPaid = row(ref);
check('staff: recording the full amount confirms the booking and issues the ticket', paid.status < 300 && bPaid.status === 'confirmed' && bPaid.payment_status === 'paid' && bPaid.live_tickets === 1, JSON.stringify({ s: paid.status, b: bPaid }));
const afterPaid = await L.rpc(eveTok, 'my_booking_payment', { p_booking_id: b.id });
check('privacy: once paid, the numbers are no longer returned', afterPaid.body?.instructions == null, JSON.stringify(afterPaid.body).slice(0, 200));
await p.reload({ waitUntil: 'domcontentloaded' }); await waitText(p, /Saved passengers/, 15000); await clickText(p, 'All', { sel: 'button' }); await waitText(p, new RegExp(ref), 15000);
const cardPaid = await p.evaluate((r) => { const c = [...document.querySelectorAll('li')].filter((d) => d.innerText.includes(r)).pop(); return c ? c.innerText.replace(/\n+/g, ' | ') : ''; }, ref);
check('portal: the confirmed booking now offers "View ticket"', /View ticket/.test(cardPaid), cardPaid.slice(0, 300));

// ---------- 5. deadline passes with nothing paid -> automatic cancel, seat released ----------
const seatsBefore2 = seatsBooked(T(807));
const second = await bookThroughWizard(T(807), 'Eve Student', '01090000002');
const ref2 = (second.page.match(/MB-[A-Z0-9]{4,}/) || [])[0];
const b2 = row(ref2);
check('expiry setup: second booking is pending and holds a seat', b2?.status === 'pending' && seatsBooked(T(807)) === seatsBefore2 + 1, JSON.stringify(b2));
sql(`update bookings set payment_due_at = now() - interval '1 minute' where id = '${b2.id}'`);
sql(`select app_private.cancel_unpaid_bookings()`);
const b2After = row(ref2);
check('expiry: unpaid booking past the deadline is cancelled with reason payment_timeout and its seat is released',
  b2After.status === 'cancelled' && b2After.cancellation_reason === 'payment_timeout' && seatsBooked(T(807)) === seatsBefore2, JSON.stringify(b2After));
const ownerAfter = await L.rpc(eveTok, 'my_booking_payment', { p_booking_id: b2.id });
check('expiry: a cancelled booking no longer returns payment instructions', ownerAfter.body?.instructions == null, JSON.stringify(ownerAfter.body).slice(0, 200));

// ---------- 6. prepayment switched off -> booked and confirmed at once, no hold page ----------
const ct = sql(`select count(*) from company_payment_settings where company_id = '${COMPANY}'`);
sql(`update company_payment_settings set require_prepayment = false where company_id = '${COMPANY}'`);
const direct = await bookThroughWizard(T(808), 'Eve Student', '01090000002');
const ref3 = (direct.page.match(/MB-[A-Z0-9]{4,}/) || [])[0];
const b3 = ref3 ? row(ref3) : null;
check('prepayment off: the booking is confirmed at once with its ticket, and the page does not ask for payment',
  /Your seat is booked/.test(direct.page) && !/Your seats are held|Amount to send/.test(direct.page) && b3?.status === 'confirmed' && b3.live_tickets === 1 && ct === '1', JSON.stringify(b3) + direct.page.slice(0, 200));
await snap(p, 'payment-off');

await browser.close();
process.exit(L.summary() ? 0 : 1);
