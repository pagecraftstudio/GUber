// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cancelMineSchema, requestSchema } from './schema';
import { makeCustomerShuttleService } from './service';
import { toAvailability, toCancelAnswer, toMyShuttleBooking, toShuttleTickets } from './types';
import type { CustomerShuttleRepository } from './repository';
import type { Availability, MyShuttleBooking } from './types';

const ID = '00000000-0000-4000-8000-000000009001';
const ID2 = '00000000-0000-4000-8000-000000009002';
const refresh = vi.fn();
const requestA = vi.fn();
const cancelA = vi.fn();
const ticketsA = vi.fn();
let enforced = false;
const trackEv = vi.fn();
vi.mock('@/lib/analytics/events', () => ({ track: (...a: unknown[]) => trackEv(...a) }));
vi.mock('next/navigation', () => ({ useRouter: () => ({ refresh }) }));
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('@/features/captcha/actions', () => ({ captchaEnforcedAction: async () => enforced }));
vi.mock('@/components/captcha/TurnstileWidget', () => ({ TurnstileWidget: ({ onToken }: { onToken: (t: string | null) => void }) => <button type="button" onClick={() => onToken('tok')}>solve</button> }));
vi.mock('./actions', () => ({ requestShuttleAction: (...a: unknown[]) => requestA(...a), cancelShuttleBookingAction: (...a: unknown[]) => cancelA(...a), shuttleTicketsAction: (...a: unknown[]) => ticketsA(...a) }));
vi.mock('@/ui/components/public/TicketQrImage', () => ({ TicketQrImage: ({ payload, label }: { payload: string; label: string }) => <img alt={label} data-payload={payload} /> }));

import { MyShuttleView } from './ui/MyShuttleView';
import { ShuttleRequestView } from './ui/ShuttleRequestView';

const av = (over: Partial<Availability['runs'][number]> = {}): Availability => ({
  day: { id: ID, serviceDate: '2026-12-01', serviceName: 'Campus', maxSeatsPerRequest: 3, requestTtlMinutes: 20 },
  runs: [{ runId: ID, runNo: 1, accepting: true, reason: null, firstPos: 0, currentName: 'Campus', busState: 'loading', capacity: 4,
    stations: [{ pos: 0, name: 'Campus', canBoard: true, freeAfter: 4 }, { pos: 1, name: 'Mid', canBoard: true, freeAfter: 2 }, { pos: 2, name: 'Port', canBoard: false, freeAfter: null }], ...over }],
});
const bk = (status: MyShuttleBooking['status'], id = ID): MyShuttleBooking => ({ bookingId: id, status, seats: 2, runId: ID, runNo: 1, fromPos: 0, toPos: 2, fromName: 'Campus', toName: 'Port', serviceName: 'Campus', serviceDate: '2026-12-01', requestedAt: '2026-12-01T08:00:00Z', expiresAt: null, decidedAt: null, cancelledAt: null, replayed: false });

beforeEach(() => { enforced = false; refresh.mockClear(); trackEv.mockReset(); requestA.mockReset(); cancelA.mockReset(); ticketsA.mockReset(); });
afterEach(cleanup);

describe('S4e data layer', () => {
  it('request validation: later destination, bounded seats, no company or customer id', () => {
    const ok = { runId: ID, fromPos: 0, toPos: 2, seats: 2, fullName: 'Lina Ali', phone: '+201000000001', key: 'k' };
    expect(requestSchema.safeParse(ok).success).toBe(true);
    expect(requestSchema.safeParse({ ...ok, toPos: 0 }).success).toBe(false);
    expect(requestSchema.safeParse({ ...ok, seats: 0 }).success).toBe(false);
    expect(requestSchema.safeParse({ ...ok, seats: 21 }).success).toBe(false);
    expect(requestSchema.safeParse({ ...ok, fullName: 'L' }).success).toBe(false);
    expect(requestSchema.safeParse({ ...ok, companyId: ID }).success).toBe(false);
    expect(requestSchema.safeParse({ ...ok, customerId: ID }).success).toBe(false);
    expect(cancelMineSchema.safeParse({ bookingId: 'nope', key: 'k' }).success).toBe(false);
  });
  it('a bad input never reaches the repository', async () => {
    const repo = { request: vi.fn(), cancel: vi.fn(), tickets: vi.fn(), availability: vi.fn(), mine: vi.fn(), profile: vi.fn() } as unknown as CustomerShuttleRepository;
    const svc = makeCustomerShuttleService(repo);
    const c = { db: {} as never, userId: ID };
    await expect(svc.request(c, { runId: 'x' })).rejects.toBeTruthy();
    await expect(svc.tickets(c, 'x')).rejects.toBeTruthy();
    await expect(svc.availability(c, 'x')).rejects.toBeTruthy();
    expect(repo.request).not.toHaveBeenCalled();
    expect(repo.tickets).not.toHaveBeenCalled();
    expect(repo.availability).not.toHaveBeenCalled();
  });
  it('maps availability (no plates or drivers), a booking, a cancel answer and tickets', () => {
    const a = toAvailability({ day: { id: ID, service_date: '2026-12-01', service_name: 'Campus', max_seats_per_request: 3, request_ttl_minutes: 15 },
      runs: [{ run_id: ID, run_no: 2, accepting: true, reason: null, first_pos: 0, bus_state: 'loading', current_name: 'Campus', capacity: 4, stations: [{ pos: 0, name: 'A', can_board: true, free_after: 3 }, { pos: 1, name: 'B', can_board: false, free_after: null }] }] });
    expect(a.day?.maxSeatsPerRequest).toBe(3);
    expect(a.runs[0]!.stations[1]).toMatchObject({ canBoard: false, freeAfter: null });
    expect(JSON.stringify(a)).not.toMatch(/plate|driver/i);
    expect(toAvailability({ day: null, runs: [] })).toEqual({ day: null, runs: [] });
    expect(toMyShuttleBooking({ booking_id: ID, status: 'requested', state: 'awaiting_confirmation', seats: 1, run_id: ID, run_no: 1, from_pos: 0, to_pos: 1, requested_at: 't', replayed: true })).toMatchObject({ status: 'requested', replayed: true });
    expect(toCancelAnswer({ outcome: 'cancelled', booking_id: ID, status: 'cancelled' }).outcome).toBe('cancelled');
    expect(toCancelAnswer({ outcome: 'already_processed', booking_id: ID, status: 'boarded' }).outcome).toBe('already_processed');
    expect(toShuttleTickets([{ ticket_id: ID, ticket_index: 1, status: 'valid', qr_payload: 'MALAKY:SHUTTLE:abc' }, { ticket_id: ID2, ticket_index: 2, status: 'boarded', qr_payload: null }]))
      .toEqual([{ ticketId: ID, index: 1, status: 'valid', payload: 'MALAKY:SHUTTLE:abc' }, { ticketId: ID2, index: 2, status: 'boarded', payload: null }]);
  });
});

describe('S4e request form', () => {
  const view = (a: Availability = av(), lang: 'en' | 'ar' = 'en') => render(<div dir={lang === 'ar' ? 'rtl' : 'ltr'}><ShuttleRequestView lang={lang} availability={a} profile={{ fullName: 'Lina Ali', phone: '+201000000001' }} /></div>);
  it('says when the shuttle is not running or no bus takes requests', () => {
    view({ day: null, runs: [] });
    expect(screen.getByText('The shuttle is not running today.')).toBeTruthy();
    cleanup();
    view(av({ accepting: false, reason: 'out_of_service' }));
    expect(screen.getByText('No bus is taking requests right now. Check again soon.')).toBeTruthy();
  });
  it('only offers stations that can still be boarded, and destinations after the chosen one', async () => {
    const u = userEvent.setup();
    view();
    const from = screen.getByLabelText('Get on at') as HTMLSelectElement;
    expect([...from.options].map((o) => o.text)).toEqual(['Choose a station', 'Campus', 'Mid']); // Port cannot be boarded
    await u.selectOptions(from, '1');
    expect([...(screen.getByLabelText('Get off at') as HTMLSelectElement).options].map((o) => o.text)).toEqual(['Choose a destination', 'Port']);
  });
  it('limits seats to the free seats on the chosen span and to the per-request maximum', async () => {
    const u = userEvent.setup();
    view();
    await u.selectOptions(screen.getByLabelText('Get on at'), '0');
    await u.selectOptions(screen.getByLabelText('Get off at'), '2');
    expect(screen.getByText('(2 free)')).toBeTruthy(); // min(4, 2) on the span 0->2
    const seats = screen.getByLabelText(/^Seats/);
    await u.clear(seats); await u.type(seats, '3');
    expect((screen.getByRole('button', { name: 'Send request' }) as HTMLButtonElement).disabled).toBe(true);
    await u.clear(seats); await u.type(seats, '2');
    expect((screen.getByRole('button', { name: 'Send request' }) as HTMLButtonElement).disabled).toBe(false);
  });
  it('sends the request with Latin digits and shows "not a seat yet" with a link to track it', async () => {
    const u = userEvent.setup();
    requestA.mockResolvedValue({ ok: true, value: bk('requested') });
    view();
    await u.selectOptions(screen.getByLabelText('Get on at'), '0');
    await u.selectOptions(screen.getByLabelText('Get off at'), '2');
    const seats = screen.getByLabelText(/^Seats/);
    await u.clear(seats); await u.type(seats, '٢');
    await u.click(screen.getByRole('button', { name: 'Send request' }));
    await waitFor(() => expect(requestA).toHaveBeenCalledTimes(1));
    expect(requestA.mock.calls[0]![0]).toMatchObject({ runId: ID, fromPos: 0, toPos: 2, seats: 2, fullName: 'Lina Ali', phone: '+201000000001' });
    expect(requestA.mock.calls[0]![0]).not.toHaveProperty('companyId');
    expect(await screen.findByText('Request sent')).toBeTruthy();
    // funnel: shown once, one press, one success, and never a property (nothing about the rider or the run)
    expect(trackEv.mock.calls.map((c) => c.slice(1))).toEqual([['shuttle_view'], ['shuttle_request_submit'], ['shuttle_request_sent']]);
    expect(screen.getByText('The company will confirm it. It is not a seat until then.')).toBeTruthy();
    expect((screen.getByRole('link', { name: 'Track your request' }) as HTMLAnchorElement).getAttribute('href')).toBe('/my-bookings/shuttle');
  });
  it('a refused request counts the press but not a success', async () => {
    const u = userEvent.setup();
    requestA.mockResolvedValue({ ok: false, code: 'conflict' });
    view();
    await u.selectOptions(screen.getByLabelText('Get on at'), '0');
    await u.selectOptions(screen.getByLabelText('Get off at'), '2');
    await u.click(screen.getByRole('button', { name: 'Send request' }));
    await waitFor(() => expect(requestA).toHaveBeenCalledTimes(1));
    expect(trackEv.mock.calls.map((c) => c[1])).toEqual(['shuttle_view', 'shuttle_request_submit']);
  });
  it('words a refusal and keeps the form so the customer can fix it', async () => {
    const u = userEvent.setup();
    requestA.mockResolvedValue({ ok: false, code: 'business_rule', detail: 'shuttle_station_passed' });
    view();
    await u.selectOptions(screen.getByLabelText('Get on at'), '0');
    await u.selectOptions(screen.getByLabelText('Get off at'), '2');
    await u.click(screen.getByRole('button', { name: 'Send request' }));
    expect(await screen.findByRole('alert')).toHaveProperty('textContent', 'The bus has already left that station. Pick a station ahead of the bus.');
    expect(screen.getByLabelText('Get on at')).toBeTruthy();
  });
  it('reuses the idempotency key for a retry of the same input and changes it when the input changes', async () => {
    const u = userEvent.setup();
    requestA.mockResolvedValue({ ok: false, code: 'rate_limited' });
    view();
    await u.selectOptions(screen.getByLabelText('Get on at'), '0');
    await u.selectOptions(screen.getByLabelText('Get off at'), '2');
    await u.click(screen.getByRole('button', { name: 'Send request' }));
    await waitFor(() => expect(requestA).toHaveBeenCalledTimes(1));
    await u.click(await screen.findByRole('button', { name: 'Send request' }));
    await waitFor(() => expect(requestA).toHaveBeenCalledTimes(2));
    expect(requestA.mock.calls[1]![0].key).toBe(requestA.mock.calls[0]![0].key);
    const seats = screen.getByLabelText(/^Seats/);
    await u.clear(seats); await u.type(seats, '2');
    await u.click(screen.getByRole('button', { name: 'Send request' }));
    await waitFor(() => expect(requestA).toHaveBeenCalledTimes(3));
    expect(requestA.mock.calls[2]![0].key).not.toBe(requestA.mock.calls[0]![0].key);
  });
  it('blocks sending until the security check is solved, and passes its token', async () => {
    enforced = true;
    process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY = 'site';
    const u = userEvent.setup();
    requestA.mockResolvedValue({ ok: true, value: bk('requested') });
    view();
    await u.selectOptions(screen.getByLabelText('Get on at'), '0');
    await u.selectOptions(screen.getByLabelText('Get off at'), '2');
    const send = await screen.findByRole('button', { name: 'Send request' });
    expect((send as HTMLButtonElement).disabled).toBe(true);
    await u.click(screen.getByRole('button', { name: 'solve' }));
    await u.click(screen.getByRole('button', { name: 'Send request' }));
    await waitFor(() => expect(requestA).toHaveBeenCalledTimes(1));
    expect(requestA.mock.calls[0]![1]).toBe('tok');
    delete process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY;
  });
  it('renders in Arabic with Arabic labels, and has no accessibility violations', async () => {
    const { container } = view(av(), 'ar');
    expect(screen.getByLabelText('الركوب من')).toBeTruthy();
    const r = await axe.run(container, { rules: { 'color-contrast': { enabled: false } } });
    expect(r.violations.map((v) => v.id)).toEqual([]);
  });
});

describe('S4e status and tickets page', () => {
  it('a waiting request is "not a confirmed seat yet": no tickets button, a cancel button, and it refreshes by itself', () => {
    vi.useFakeTimers();
    render(<MyShuttleView lang="en" bookings={[bk('requested')]} serviceHref={null} />);
    expect(screen.getByText('Waiting for the company')).toBeTruthy();
    expect(screen.getByText('Not a confirmed seat yet. The company is deciding.')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Show my tickets' })).toBeNull();
    expect(screen.getByRole('button', { name: 'Cancel request' })).toBeTruthy();
    vi.advanceTimersByTime(10_500);
    expect(refresh).toHaveBeenCalled();
    vi.useRealTimers();
  });
  it('a confirmed booking offers tickets; a QR per seat appears only after pressing, and a boarded seat shows no code', async () => {
    const u = userEvent.setup();
    ticketsA.mockResolvedValue({ ok: true, value: [{ ticketId: ID, index: 1, status: 'valid', payload: 'MALAKY:SHUTTLE:abc' }, { ticketId: ID2, index: 2, status: 'boarded', payload: null }] });
    render(<MyShuttleView lang="en" bookings={[bk('confirmed')]} serviceHref={null} />);
    expect(screen.queryByText('Not a confirmed seat yet. The company is deciding.')).toBeNull();
    expect(screen.queryAllByRole('img')).toHaveLength(0);
    await u.click(screen.getByRole('button', { name: 'Show my tickets' }));
    expect((await screen.findAllByRole('img'))).toHaveLength(1);
    expect(screen.getByRole('img').getAttribute('data-payload')).toBe('MALAKY:SHUTTLE:abc');
    expect(screen.getByText('Used')).toBeTruthy();
    expect(ticketsA).toHaveBeenCalledWith(ID);
  });
  it('closed bookings offer neither cancel nor tickets, and do not trigger auto refresh', () => {
    vi.useFakeTimers();
    render(<MyShuttleView lang="en" bookings={[bk('expired', ID), bk('no_show', ID2)]} serviceHref={null} />);
    expect(screen.queryByRole('button', { name: /Cancel/ })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Show my tickets' })).toBeNull();
    vi.advanceTimersByTime(30_000);
    expect(refresh).not.toHaveBeenCalled();
    vi.useRealTimers();
  });
  it('cancel: says cancelled, or says it could not be cancelled any more', async () => {
    const u = userEvent.setup();
    cancelA.mockResolvedValueOnce({ ok: true, value: { outcome: 'cancelled', bookingId: ID, status: 'cancelled' } });
    render(<MyShuttleView lang="en" bookings={[bk('requested')]} serviceHref={null} />);
    await u.click(screen.getByRole('button', { name: 'Cancel request' }));
    expect(await screen.findByText('Cancelled.')).toBeTruthy();
    cleanup();
    cancelA.mockResolvedValueOnce({ ok: true, value: { outcome: 'already_processed', bookingId: ID, status: 'boarded' } });
    render(<MyShuttleView lang="en" bookings={[bk('confirmed')]} serviceHref={null} />);
    await u.click(screen.getByRole('button', { name: 'Cancel booking' }));
    expect(await screen.findByText('This booking could not be cancelled any more. The list is updated.')).toBeTruthy();
  });
  it('shows the empty state, Arabic text, and has no accessibility violations', async () => {
    const { container } = render(<div dir="rtl"><MyShuttleView lang="ar" bookings={[bk('requested'), bk('confirmed', ID2)]} serviceHref={null} /></div>);
    expect(screen.getByText('بانتظار الشركة')).toBeTruthy();
    expect(screen.getByText('ليس مقعداً مؤكداً بعد. الشركة تنظر في الطلب.')).toBeTruthy();
    const r = await axe.run(container, { rules: { 'color-contrast': { enabled: false } } });
    expect(r.violations.map((v) => v.id)).toEqual([]);
    cleanup();
    render(<MyShuttleView lang="en" bookings={[]} serviceHref={null} />);
    expect(screen.getByText('No shuttle requests yet.')).toBeTruthy();
  });
});
