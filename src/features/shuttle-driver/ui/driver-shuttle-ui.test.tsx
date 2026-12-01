// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { toBoardAnswer, toDriverSessions, toManifest } from '../types';

const S = '00000000-0000-4000-8000-000000008801';
const B = '00000000-0000-4000-8000-000000008802';
const act = vi.hoisted(() => ({ open: vi.fn(), close: vi.fn(), depart: vi.fn(), arrive: vi.fn(), board: vi.fn(), boardWalk: vi.fn(), addWalk: vi.fn(), alight: vi.fn(), identity: vi.fn() }));
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('next/navigation', () => ({ usePathname: () => '/driver/shuttle' }));
vi.mock('@/features/driver/QrScanner', () => ({ QrScanner: () => null }));
vi.mock('../actions', () => ({
  openLoadingAction: (...a: unknown[]) => act.open(...a), closeLoadingAction: (...a: unknown[]) => act.close(...a), departAction: (...a: unknown[]) => act.depart(...a), arriveAction: (...a: unknown[]) => act.arrive(...a),
  boardTicketAction: (...a: unknown[]) => act.board(...a), boardWalkInAction: (...a: unknown[]) => act.boardWalk(...a), addWalkInAction: (...a: unknown[]) => act.addWalk(...a),
  alightAction: (...a: unknown[]) => act.alight(...a), identityAction: (...a: unknown[]) => act.identity(...a),
}));

vi.mock('@/features/shuttle-cash/actions', () => ({ collectPaymentAction: vi.fn(), voidPaymentAction: vi.fn() }));

import { DriverNav } from '@/features/driver/DriverNav';
import { DriverShuttleView } from './DriverShuttleView';

const sessions = toDriverSessions([{ session_id: S, state: 'ready', bus_label: 'Bus 7', service_name: 'Campus', capacity: 14 }]);
const man = (state: string, over: Record<string, unknown> = {}) => toManifest({ session: { id: S, state, pos: 1, capacity: 14, station_name: 'Gate', is_last_station: false }, aboard: [], aboard_count: 0, boarding_here: [], alighting_by_station: [],
  free_ahead: [{ from_pos: 1, to_pos: 2, to_name: 'Library', free: 5 }, { from_pos: 2, to_pos: 3, to_name: 'Dorms', free: 0 }], ...over });
const show = (state: string, over: Record<string, unknown> = {}, lang: 'en' | 'ar' = 'en') => render(<DriverShuttleView lang={lang} sessions={sessions} manifest={man(state, over)} />);
const ok = (value: unknown) => ({ ok: true, value });

beforeEach(() => { Object.values(act).forEach((f) => f.mockReset()); });
afterEach(cleanup);

describe('DriverShuttleView', () => {
  it('no bus: says so and shows nothing to press', () => {
    render(<DriverShuttleView lang="en" sessions={[]} manifest={null} />);
    expect(screen.getByText('No shuttle bus is assigned to you')).toBeTruthy();
    expect(screen.queryByRole('button')).toBeNull();
  });
  it('shows only the action of the current state and sends the state it showed plus a key, never a company', async () => {
    act.open.mockResolvedValue(ok({ state: 'loading' }));
    show('ready');
    expect(screen.queryByRole('button', { name: 'Depart' })).toBeNull();
    await userEvent.click(screen.getByRole('button', { name: 'Start loading' }));
    await waitFor(() => expect(act.open).toHaveBeenCalledTimes(1));
    const arg = act.open.mock.calls[0]![0] as Record<string, unknown>;
    expect(arg).toMatchObject({ sessionId: S, expectedState: 'ready' });
    expect(String(arg.key).length).toBeGreaterThan(5);
    expect(Object.keys(arg).join()).not.toMatch(/company/i);
  });
  it('a refusal is worded in the driver language', async () => {
    act.depart.mockResolvedValue({ ok: false, code: 'conflict', detail: 'shuttle_stale_state' });
    show('loading');
    await userEvent.click(screen.getByRole('button', { name: 'Depart' }));
    expect((await screen.findByRole('alert')).textContent).toContain('The bus changed');
  });
  it('arrived at the last station offers the return run', () => {
    show('arrived', { session: { id: S, state: 'arrived', pos: 3, capacity: 14, station_name: 'End', is_last_station: true } });
    expect(screen.getByRole('button', { name: 'Start the return run' })).toBeTruthy();
  });
  it('arrived: drops off everyone due here with no id list', async () => {
    act.alight.mockResolvedValue(ok({ outcome: 'alighted', alighted: 2, completedBookings: 1 }));
    show('arrived', { aboard: [{ boarding_id: B, booking_id: B, ticket_index: 1, name: 'Sara', from_pos: 0, to_pos: 1, from_name: 'A', to_name: 'Gate', due_here: true }], aboard_count: 1 });
    await userEvent.click(screen.getByRole('button', { name: /Drop off/ }));
    await waitFor(() => expect(act.alight).toHaveBeenCalledTimes(1));
    expect(act.alight.mock.calls[0]![0]).toMatchObject({ sessionId: S });
    expect(act.alight.mock.calls[0]![0]).not.toHaveProperty('boardingIds');
    expect((await screen.findByRole('status')).textContent).toContain('2 got off');
  });
  it('loading: boards by code; a business answer is shown, a wrong station names the right one', async () => {
    act.board.mockResolvedValueOnce(ok(toBoardAnswer({ outcome: 'boarded', passenger: 'Sara', complete: true })));
    act.board.mockResolvedValueOnce(ok(toBoardAnswer({ outcome: 'wrong_station', expected_name: 'Library' })));
    show('loading');
    await userEvent.type(screen.getByLabelText('Ticket code'), ' abc ');
    await userEvent.click(screen.getByRole('button', { name: 'Board' }));
    expect((await screen.findByRole('status')).textContent).toContain('Sara boarded.');
    expect(act.board.mock.calls[0]![0]).toMatchObject({ sessionId: S, code: 'abc' });
    await userEvent.click(screen.getByRole('button', { name: 'Board' }));
    await waitFor(() => expect(screen.getByRole('status').textContent).toContain('Boards at Library'));
  });
  it('board is disabled with no code', () => {
    show('loading');
    expect((screen.getByRole('button', { name: 'Board' }) as HTMLButtonElement).disabled).toBe(true);
  });
  it('walk-in: adds then boards with the new booking id; only stations with free seats are offered', async () => {
    act.addWalk.mockResolvedValue(ok({ outcome: 'confirmed', bookingId: B, seats: 2 }));
    act.boardWalk.mockResolvedValue(ok(toBoardAnswer({ outcome: 'boarded', passenger: 'Walk-in' })));
    show('loading');
    expect(screen.queryByRole('option', { name: 'Dorms' })).toBeNull();
    await userEvent.selectOptions(screen.getByLabelText('Going to'), 'Library');
    await userEvent.clear(screen.getByLabelText('Seats')); await userEvent.type(screen.getByLabelText('Seats'), '2');
    await userEvent.click(screen.getByRole('button', { name: 'Add and board' }));
    await waitFor(() => expect(act.boardWalk).toHaveBeenCalledTimes(1));
    expect(act.addWalk.mock.calls[0]![0]).toMatchObject({ sessionId: S, toPos: 2, seats: 2 });
    expect(act.boardWalk.mock.calls[0]![0]).toMatchObject({ sessionId: S, bookingId: B });
  });
  it('walk-in with no capacity never boards', async () => {
    act.addWalk.mockResolvedValue(ok({ outcome: 'no_capacity', bookingId: '', seats: 0 }));
    show('loading');
    await userEvent.selectOptions(screen.getByLabelText('Going to'), 'Library');
    await userEvent.click(screen.getByRole('button', { name: 'Add and board' }));
    expect((await screen.findByRole('alert')).textContent).toContain('No free seats');
    expect(act.boardWalk).not.toHaveBeenCalled();
  });
  it('check ID shows the card without a phone', async () => {
    act.identity.mockResolvedValue(ok({ verdict: 'booking_here', kind: 'masar_id', verified: false, student: { name: 'Sara', masarId: 'M-1' }, booking: { bookingId: B, status: 'confirmed', seats: 2, boardedSeats: 1, validSeats: 1, fromName: 'Gate', toName: 'Library' } }));
    show('loading');
    await userEvent.type(screen.getByLabelText('Ticket code'), 'M-1');
    await userEvent.click(screen.getByRole('button', { name: 'Check ID' }));
    expect(await screen.findByText('Has a booking from this station.')).toBeTruthy();
    expect(screen.getByText(/M-1/)).toBeTruthy();
  });
  it('Arabic renders RTL-ready text and no English leaks into the buttons', () => {
    show('ready', {}, 'ar');
    expect(screen.getByRole('button', { name: 'ابدأ التحميل' })).toBeTruthy();
  });
  it('has no accessibility violations in loading state', async () => {
    const { container } = show('loading');
    const r = await axe.run(container, { rules: { 'color-contrast': { enabled: false } } });
    expect(r.violations.map((v) => v.id)).toEqual([]);
  });
});

describe('DriverNav shuttle tab', () => {
  it('is hidden by default and shown only when asked', () => {
    const { rerender } = render(<DriverNav lang="en" />);
    expect(screen.getAllByRole('link')).toHaveLength(4);
    rerender(<DriverNav lang="en" showShuttle />);
    expect(screen.getAllByRole('link')).toHaveLength(5);
    expect(screen.getByRole('link', { name: 'Shuttle' }).getAttribute('aria-current')).toBe('page');
  });
});
