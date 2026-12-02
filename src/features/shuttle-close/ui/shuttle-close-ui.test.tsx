// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { toDayLedger, toReconcileAnswer, toCloseAnswer } from '../types';

const act = vi.hoisted(() => ({ close: vi.fn(), rec: vi.fn() }));
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('../actions', () => ({ closeDayAction: (...a: unknown[]) => act.close(...a), reconcileDayAction: (...a: unknown[]) => act.rec(...a) }));

import { DashboardLangProvider } from '@/features/dashboard/lang';
import { CloseView } from './CloseView';

const D = '00000000-0000-4000-8000-000000009401';
const C = '00000000-0000-4000-8000-000000009402';
const totals = { due: 20, collected: 15, outstanding: 5, pass_bookings: 0, unpaid_bookings: 1 };
const ledger = (status: string, extra: Record<string, unknown> = {}) => toDayLedger({ day: { id: D, status, service_date: '2026-12-02' }, ...extra });
const open = ledger('open', { blockers: { sessions_live: 1, legs_in_transit: 0, aboard: 2, live_sessions: [{ session_id: C, plate: 'A1', state: 'live' }] }, cash: { totals, expected: [] } });
const closed = ledger('closed', { cash: { totals, expected: [{ collector_id: C, name: 'Sam', role: 'driver', method: 'cash', expected: 15 }] } });
const att = { halted: 1, overdueLegs: 0, requestsWaiting: 2 };
const view = (l: ReturnType<typeof toDayLedger> | null, o: Partial<React.ComponentProps<typeof CloseView>> = {}) =>
  render(<DashboardLangProvider value="en"><CloseView services={[{ id: 's', name: 'Campus' }]} serviceId="s" ledger={l} canClose canReconcile attention={att} {...o} /></DashboardLangProvider>);

beforeEach(() => { act.close.mockReset(); act.rec.mockReset(); });
afterEach(cleanup);

describe('CloseView', () => {
  it('open day: shows blockers and attention, close press sends only the day id', async () => {
    act.close.mockResolvedValue({ ok: true, value: toCloseAnswer({ outcome: 'blocked', blockers: { sessions_live: 1, legs_in_transit: 0, aboard: 2 } }) });
    view(open);
    expect(screen.getByText('1 bus(es) halted')).toBeTruthy();
    expect(screen.getByText('2 request(s) waiting for a decision')).toBeTruthy();
    expect(screen.getByText('2 passenger(s) still aboard')).toBeTruthy();
    await userEvent.click(screen.getByRole('button', { name: 'Close the day' }));
    await waitFor(() => expect(act.close).toHaveBeenCalledWith(D));
    expect(await screen.findByText('The day cannot be closed yet.')).toBeTruthy();
  });
  it('closed day: reconcile sends declared amounts and the note, never a company', async () => {
    act.rec.mockResolvedValue({ ok: true, value: toReconcileAnswer({ outcome: 'note_required' }) });
    view(closed);
    const input = screen.getByLabelText('Handed in'); await userEvent.clear(input); await userEvent.type(input, '10');
    await userEvent.type(screen.getByLabelText(/Note/), 'short');
    await userEvent.click(screen.getByRole('button', { name: 'Reconcile cash' }));
    await waitFor(() => expect(act.rec).toHaveBeenCalledTimes(1));
    const arg = act.rec.mock.calls[0]![0] as Record<string, unknown>;
    expect(arg).toEqual({ dayId: D, declared: [{ collectorId: C, method: 'cash', amount: 10 }], note: 'short' });
    expect(await screen.findByText("Add a note: an amount differs from what was expected.")).toBeTruthy();
  });
  it('a viewer without reconcile permission gets no form', () => {
    view(closed, { canReconcile: false });
    expect(screen.queryByRole('button', { name: 'Reconcile cash' })).toBeNull();
  });
  it.each([['open', open], ['closed', closed], ['none', null]] as const)('no axe violations (%s)', async (_n, l) => {
    const { container } = view(l);
    expect((await axe.run(container)).violations).toEqual([]);
  });
});
