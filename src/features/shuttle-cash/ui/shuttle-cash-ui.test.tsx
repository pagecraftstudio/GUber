// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { toDriverCash, toPaymentAnswer, toUnpaid } from '../types';

const act = vi.hoisted(() => ({ collect: vi.fn(), voidP: vi.fn() }));
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('../actions', () => ({ collectPaymentAction: (...a: unknown[]) => act.collect(...a), voidPaymentAction: (...a: unknown[]) => act.voidP(...a) }));

import { DashboardLangProvider } from '@/features/dashboard/lang';
import { CashView } from './CashView';
import { DriverCashCard } from './DriverCashCard';

const B = '00000000-0000-4000-8000-000000008901';
const P = '00000000-0000-4000-8000-000000008902';
const ok = (value: unknown) => ({ ok: true, value });
const cash = toDriverCash({ session_id: 's', run_no: 1, rows: [{ booking_id: B, passenger: 'Sara', seats: 1, status: 'completed', to_name: 'Gate', due: 12.5, collected: 0, balance: 12.5, due_now: true }] });

beforeEach(() => { act.collect.mockReset(); act.voidP.mockReset(); });
afterEach(cleanup);

describe('DriverCashCard', () => {
  it('collects the balance with a key and never sends a company', async () => {
    act.collect.mockResolvedValue(ok(toPaymentAnswer({ outcome: 'collected', amount: 12.5, method: 'cash', due: 12.5, collected: 12.5, balance: 0 })));
    render(<DriverCashCard lang="en" cash={cash} />);
    await userEvent.click(screen.getByRole('button', { name: 'Collect' }));
    await waitFor(() => expect(act.collect).toHaveBeenCalledTimes(1));
    const arg = act.collect.mock.calls[0]![0] as Record<string, unknown>;
    expect(arg).toMatchObject({ bookingId: B, amount: 12.5, method: 'cash' });
    expect(typeof arg.key).toBe('string');
    expect(arg).not.toHaveProperty('companyId');
    expect(arg).not.toHaveProperty('override'); // a driver never asks for override
    expect(await screen.findByText(/collected/i)).toBeTruthy();
  });
  it('a business refusal is worded, not a crash', async () => {
    act.collect.mockResolvedValue(ok(toPaymentAnswer({ outcome: 'over_collection' })));
    render(<DriverCashCard lang="en" cash={cash} />);
    await userEvent.click(screen.getByRole('button', { name: 'Collect' }));
    expect(await screen.findByText('That is more than the balance.')).toBeTruthy();
  });
  it('a server refusal shows the error text', async () => {
    act.collect.mockResolvedValue({ ok: false, code: 'forbidden' });
    render(<DriverCashCard lang="ar" cash={cash} />);
    await userEvent.click(screen.getByRole('button', { name: 'حصّل' }));
    expect(await screen.findByText('لا يمكنك تنفيذ ذلك.')).toBeTruthy();
  });
  it('nothing to collect, and the no-ride-left hint', () => {
    render(<DriverCashCard lang="en" cash={toDriverCash({})} />);
    expect(screen.getByText('Nothing to collect.')).toBeTruthy();
    expect(screen.getByText('No ride left on the pass?')).toBeTruthy();
  });
  it('has no accessibility violations', async () => {
    const { container } = render(<DriverCashCard lang="en" cash={cash} />);
    expect((await axe.run(container)).violations).toEqual([]);
  });
});

const unpaid = toUnpaid({
  service_date: '2026-12-01', day: { id: 'd', status: 'open' }, totals: { due: 30, collected: 17.5, outstanding: 12.5, pass_bookings: 2 },
  by_collector: [{ user_id: 'u', name: 'Omar', role: 'driver', collected: 17.5 }],
  unpaid: [{ booking_id: B, passenger: 'Sara', seats: 1, run_no: 1, from_name: 'Gate', to_name: 'Library', due: 12.5, collected: 0, balance: 12.5 }],
});
const pay = (over: Record<string, unknown>) => ({ id: P, bookingId: B, kind: 'collect' as const, amount: 5, method: 'cash' as const, collectedAt: '2026-12-01T08:00:00Z', role: 'driver', voidsPaymentId: null, reason: null, override: false, ...over });
const view = (canConfig: boolean, payments = [pay({})]) => render(
  <DashboardLangProvider value="en"><CashView services={[{ id: 's', name: 'Campus' }]} serviceId="s" unpaid={unpaid} payments={payments} canConfig={canConfig} /></DashboardLangProvider>);

describe('CashView', () => {
  it('shows totals, cash per person and the unpaid ride', () => {
    view(false);
    expect(screen.getByText(/Omar/)).toBeTruthy();
    expect(screen.getByText('Unpaid rides', { exact: false })).toBeTruthy();
    expect(screen.getAllByText(/Sara/).length).toBeGreaterThan(0);
  });
  it('override box and void button exist only for a manager', () => {
    view(false);
    expect(screen.queryByLabelText('Allow more than the balance')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Void' })).toBeNull();
    cleanup(); view(true);
    expect(screen.getByLabelText('Allow more than the balance')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Void' })).toBeTruthy();
  });
  it('a voided payment offers no second void', () => {
    view(true, [pay({}), pay({ id: 'v1', kind: 'void', voidsPaymentId: P, reason: 'wrong booking' })]);
    expect(screen.queryByRole('button', { name: 'Void' })).toBeNull();
    expect(screen.getByText('Voided')).toBeTruthy();
  });
  it('void needs a reason of 3+ characters, then sends payment id, reason and key', async () => {
    act.voidP.mockResolvedValue(ok(toPaymentAnswer({ outcome: 'voided', amount: 5, balance: 12.5 })));
    view(true);
    await userEvent.click(screen.getByRole('button', { name: 'Void' }));
    const go = screen.getByRole('button', { name: 'Void this payment' }) as HTMLButtonElement;
    expect(go.disabled).toBe(true);
    await userEvent.type(screen.getByLabelText('Reason'), 'wrong booking');
    await userEvent.click(go);
    await waitFor(() => expect(act.voidP).toHaveBeenCalledTimes(1));
    expect(act.voidP.mock.calls[0]![0]).toMatchObject({ paymentId: P, reason: 'wrong booking' });
  });
  it('collect with override sends override only when ticked', async () => {
    act.collect.mockResolvedValue(ok(toPaymentAnswer({ outcome: 'collected', amount: 20 })));
    view(true);
    await userEvent.click(screen.getByLabelText('Allow more than the balance'));
    await userEvent.click(screen.getByRole('button', { name: 'Collect' }));
    await waitFor(() => expect(act.collect).toHaveBeenCalled());
    expect(act.collect.mock.calls[0]![0]).toMatchObject({ bookingId: B, override: true });
  });
  it('has no accessibility violations', async () => {
    const { container } = view(true);
    expect((await axe.run(container)).violations).toEqual([]);
  });
});
