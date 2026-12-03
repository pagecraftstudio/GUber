// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('next/navigation', () => ({ useRouter: () => ({ refresh: () => undefined }) }));
import { DashboardLangProvider } from '@/features/dashboard/lang';
import { ManifestView } from './ManifestView';
import type { BoardBooking, RequestsBoard } from './types';

const b = (o: Partial<BoardBooking>): BoardBooking => ({ id: 'b', status: 'confirmed', source: 'request', seats: 1, fromPos: 0, toPos: 2, fromName: 'A', toName: 'C', customerName: 'Sam', customerPhone: '+2010', requestedAt: '', expiresAt: null,
  decidedAt: null, cancelledAt: null, decidedByName: null, cancelledByName: null, freeOnSpan: 0, fits: true, canBoard: true, liveTickets: 1, ...o });
const board = (canSeePhone: boolean): RequestsBoard => ({ serviceDate: '2026-12-03', pending: 0, canSeePhone, day: { id: 'd', status: 'open', serviceName: 'S', requestTtlMinutes: 20, allowWalkIn: true },
  runs: [{ runId: 'r', runNo: 1, direction: 'forward', runStatus: 'active', sessionId: 's', busState: 'arrived', plate: 'P1', driverName: 'Dina', capacity: 10, currentPos: 2, currentName: 'C', accepting: true, reason: null, firstPos: 0, pending: 0, hops: [],
    bookings: [b({ id: '1', status: 'boarded', toPos: 2 }), b({ id: '2', status: 'completed', customerName: 'Omar', toPos: 1, toName: 'B' }), b({ id: '3', status: 'confirmed', customerName: null, source: 'walk_in', liveTickets: 0 })] }] });
const view = (o: Partial<React.ComponentProps<typeof ManifestView>> = {}, lang: 'en' | 'ar' = 'en') =>
  render(<DashboardLangProvider value={lang}><ManifestView services={[{ id: 's', name: 'Campus' }]} serviceId="s" board={board(false)} unpaid={null} {...o} /></DashboardLangProvider>);
afterEach(cleanup);

describe('ManifestView', () => {
  it('shows the phases, hides phone and money from staff without those permissions', () => {
    view();
    expect(screen.getByText(/Getting off now/)).toBeTruthy(); expect(screen.getByText(/Dropped off/)).toBeTruthy(); expect(screen.getByText(/Waiting ·/)).toBeTruthy();
    expect(screen.queryByText('+2010')).toBeNull(); expect(screen.queryByText(/Unpaid|Settled/)).toBeNull(); expect(screen.queryByText('Payment')).toBeNull();
  });
  it('with shuttle.cash: unpaid shows the balance, a paid completed ride shows Settled; with customers.read: phone shows', () => {
    view({ board: board(true), unpaid: { '2': 5 } });
    expect(screen.getByText(/Unpaid/)).toBeTruthy(); expect(screen.getAllByText('+2010').length).toBeGreaterThan(0);
    cleanup(); view({ unpaid: {} });
    expect(screen.getByText('Settled')).toBeTruthy();
  });
  it('a walk-in without a name and a ticket count are labelled', () => {
    view(); expect(screen.getByText('Walk-in')).toBeTruthy(); expect(screen.getByText('No ticket')).toBeTruthy();
  });
  it.each([['en'], ['ar']] as const)('no axe violations (%s) and no day / no service states render', async (lang) => {
    const { container } = view({ unpaid: { '2': 5 } }, lang);
    expect((await axe.run(container)).violations).toEqual([]);
    cleanup(); view({ board: { ...board(false), day: null } }, lang); view({ services: [], serviceId: null, board: null }, lang);
  });
});
