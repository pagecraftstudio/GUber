// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const act = vi.hoisted(() => ({ driver: vi.fn(), vehicle: vi.fn(), halt: vi.fn(), resume: vi.fn(), move: vi.fn() }));
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('next/navigation', () => ({ useRouter: () => ({ refresh: vi.fn() }) }));
vi.mock('@/features/dashboard/form-actions', () => ({ createBusFormAction: vi.fn(), createDriverFormAction: vi.fn(), createPlanFormAction: vi.fn() }));
vi.mock('../actions', () => ({
  replaceShuttleDriverFormAction: (...a: unknown[]) => act.driver(...a), replaceShuttleVehicleFormAction: (...a: unknown[]) => act.vehicle(...a),
  haltShuttleSessionFormAction: (...a: unknown[]) => act.halt(...a), resumeShuttleSessionFormAction: (...a: unknown[]) => act.resume(...a), moveShuttleBookingFormAction: (...a: unknown[]) => act.move(...a),
}));

import { DashboardLangProvider } from '@/features/dashboard/lang';
import type { Lang } from '@/features/dashboard/messages';
import type { ShuttleOverview } from '@/features/shuttle/types';
import { AssignmentsView, type AssignmentsViewProps } from './AssignmentsView';
import { MoveBookingForm } from './MoveBookingForm';

const S1 = '00000000-0000-4000-8000-000000009801';
const S2 = '00000000-0000-4000-8000-000000009802';
const B1 = '00000000-0000-4000-8000-000000009811';
const B2 = '00000000-0000-4000-8000-000000009812';
const D1 = '00000000-0000-4000-8000-000000009821';
const D2 = '00000000-0000-4000-8000-000000009822';
const D3 = '00000000-0000-4000-8000-000000009823';
const BUS3 = '00000000-0000-4000-8000-000000009813';
const sess = (id: string, state: string, busId: string, plate: string, driverId: string, name: string) => ({ id, state, runId: 'r', runNo: 1, direction: 'forward', capacity: 4, busId, plate, driverId, driverName: name, stationPos: 0, stationName: 'Gate' });
const overview = { serviceDate: '2026-12-02', day: { id: 'd', status: 'open', openedAt: 'x', stations: [{ idx: 0, stopId: 'a', name: 'Gate' }, { idx: 1, stopId: 'b', name: 'Mall' }, { idx: 2, stopId: 'c', name: 'Port' }] },
  sessions: [sess(S1, 'in_transit', B1, 'AAA-1', D1, 'Omar'), sess(S2, 'out_of_service', B2, 'BBB-2', D2, 'Hany')] } as unknown as ShuttleOverview;
const props = (o: Partial<AssignmentsViewProps> = {}): AssignmentsViewProps => ({
  services: [{ id: 's', name: 'Campus' }], serviceId: 's', overview, haltedIds: [S2], history: [], buses: [{ id: BUS3, plate: 'CCC-3', capacity: 6 }, { id: B1, plate: 'AAA-1', capacity: 4 }], drivers: [{ id: D3, name: 'Sami' }],
  canAssign: true, canConfig: true, ...o,
});
const view = (p: AssignmentsViewProps, lang: Lang = 'en') => render(<DashboardLangProvider value={lang}><AssignmentsView {...p} /></DashboardLangProvider>);
const box = (summary: string) => within(screen.getByText(summary, { selector: 'summary' }).closest('details') as HTMLElement);
const ok = (outcome: unknown) => ({ status: 'success', message: 'saved', nonce: 1, outcome });

beforeEach(() => Object.values(act).forEach((f) => f.mockReset()));
afterEach(cleanup);

describe('AssignmentsView', () => {
  it('shows the halt button only for a bus on the road, and resume only for a halted one', () => {
    view(props());
    expect(screen.getAllByText('Bus broke down on the road')).toHaveLength(1); // S1 in_transit only
    expect(screen.getAllByText('Send a replacement bus')).toHaveLength(1);      // S2 halted only
    expect(screen.getByText('Halted on the road', { exact: false })).toBeTruthy();
    expect(screen.queryByText('Replace the bus here')).toBeNull();              // neither is standing at a station
  });
  it('a user without shuttle.config never sees halt or resume; without assign never sees the swaps', () => {
    view(props({ canConfig: false, canAssign: false }));
    expect(screen.queryByText('Bus broke down on the road')).toBeNull();
    expect(screen.queryByText('Send a replacement bus')).toBeNull();
    expect(screen.queryByText('Replace the driver')).toBeNull();
  });
  it('offers only buses and drivers that are free (not in a live session)', async () => {
    view(props());
    const picker = screen.getAllByLabelText('Replacement bus')[0] as HTMLSelectElement;
    expect([...picker.options].map((o) => o.text)).toEqual(['—', 'CCC-3 (6)']); // AAA-1 runs today
    const drv = screen.getAllByLabelText('New driver')[0] as HTMLSelectElement;
    expect([...drv.options].map((o) => o.text)).toEqual(['—', 'Sami']);
  });
  it('a closed day shows no controls', () => {
    view(props({ overview: { ...overview, day: { ...overview.day!, status: 'closed' } } }));
    expect(screen.queryByText('Bus broke down on the road')).toBeNull();
    expect(screen.getByText('This day is not open, so nothing can be changed.')).toBeTruthy();
  });
  it('halt: sends the session, a reason and a key, never a company, and words the answer', async () => {
    act.halt.mockResolvedValue(ok({ code: 'halted', n: 4 }));
    view(props({ overview: { ...overview, sessions: [overview.sessions[0]!] }, haltedIds: [] }));
    await userEvent.click(screen.getByText('Bus broke down on the road'));
    await userEvent.type(box('Bus broke down on the road').getByLabelText(/Reason/), 'engine fire');
    await userEvent.click(box('Bus broke down on the road').getByRole('button', { name: 'Mark the bus as halted' }));
    await waitFor(() => expect(act.halt).toHaveBeenCalledTimes(1));
    const fd = act.halt.mock.calls[0]![1] as FormData;
    expect(fd.get('sessionId')).toBe(S1); expect(fd.get('reason')).toBe('engine fire'); expect(String(fd.get('key')).length).toBeGreaterThan(5); expect(fd.has('companyId')).toBe(false);
    expect(await screen.findByText(/Bus marked as halted. 4 passenger bookings still aboard/)).toBeTruthy();
  });
  it('resume with a too-small bus lists the overloaded hops by name and says nothing changed', async () => {
    act.resume.mockResolvedValue(ok({ code: 'resume_no_capacity', seats: 2, segs: [0, 1], over: [{ seats: 2, from: 0, to: 2 }] }));
    view(props());
    await userEvent.click(screen.getByText('Send a replacement bus'));
    await userEvent.selectOptions(screen.getByLabelText('Replacement bus', { selector: 'select[id*="newBusId-' + S2 + '"]' }), BUS3);
    await userEvent.type(screen.getAllByLabelText(/Reason/).at(-1)!, 'spare bus');
    await userEvent.click(screen.getByRole('button', { name: 'Continue the trip' }));
    expect(await screen.findByText(/Gate → Mall, Mall → Port/)).toBeTruthy();
    expect(screen.getByText(/Nothing was changed/)).toBeTruthy();
  });
  it('the key is stable across two presses while the first is unanswered, and changes after an answer', async () => {
    let resolve!: (v: unknown) => void;
    act.driver.mockImplementationOnce(() => new Promise((r) => { resolve = r; }));
    view(props({ overview: { ...overview, sessions: [overview.sessions[0]!] }, haltedIds: [] }));
    await userEvent.click(screen.getByText('Replace the driver', { selector: 'summary' }));
    await userEvent.selectOptions(box('Replace the driver').getByLabelText('New driver'), D3);
    await userEvent.type(box('Replace the driver').getByLabelText(/Reason/), 'driver sick');
    const btn = box('Replace the driver').getByRole('button', { name: 'Replace the driver' });
    await userEvent.click(btn); await userEvent.click(btn);
    expect(act.driver).toHaveBeenCalledTimes(1); // the second press is ignored while pending
    const key1 = (act.driver.mock.calls[0]![1] as FormData).get('key');
    resolve(ok({ code: 'driver_replaced' }));
    expect(await screen.findByText(/Driver replaced/)).toBeTruthy();
    act.driver.mockResolvedValueOnce(ok({ code: 'driver_replaced' }));
    await userEvent.click(box('Replace the driver').getByRole('button', { name: 'Replace the driver' }));
    await waitFor(() => expect(act.driver).toHaveBeenCalledTimes(2));
    expect((act.driver.mock.calls[1]![1] as FormData).get('key')).not.toBe(key1);
  });
  it('renders in Arabic and has no accessibility violations', async () => {
    const { container } = view(props(), 'ar');
    expect(screen.getByText('السائقون والحافلات')).toBeTruthy();
    const res = await axe.run(container, { rules: { 'color-contrast': { enabled: false } } });
    expect(res.violations.map((v) => v.id)).toEqual([]);
  });
});

describe('MoveBookingForm', () => {
  const targets = [{ id: 'run2', label: 'Run 2 · BBB-2', hops: ['Gate → Mall', 'Mall → Port'] }];
  it('moves with a run, a reason and a key; every business answer is worded', async () => {
    act.move.mockResolvedValue(ok({ code: 'too_late' }));
    render(<DashboardLangProvider value="en"><MoveBookingForm bookingId={B1} targets={targets} /></DashboardLangProvider>);
    await userEvent.click(screen.getByText('Move to another run'));
    await userEvent.selectOptions(screen.getByLabelText('Run'), 'run2');
    await userEvent.type(screen.getByLabelText(/Reason/), 'bus broke down');
    await userEvent.click(screen.getByRole('button', { name: 'Move the booking' }));
    await waitFor(() => expect(act.move).toHaveBeenCalledTimes(1));
    const fd = act.move.mock.calls[0]![1] as FormData;
    expect(fd.get('bookingId')).toBe(B1); expect(fd.get('toRunId')).toBe('run2'); expect(fd.has('companyId')).toBe(false);
    expect(await screen.findByText(/already left the passenger/)).toBeTruthy();
  });
  it('no_capacity names the hops of the TARGET run', async () => {
    act.move.mockResolvedValue(ok({ code: 'move_no_capacity', segs: [1] }));
    render(<DashboardLangProvider value="en"><MoveBookingForm bookingId={B1} targets={targets} /></DashboardLangProvider>);
    await userEvent.click(screen.getByText('Move to another run'));
    await userEvent.selectOptions(screen.getByLabelText('Run'), 'run2');
    await userEvent.type(screen.getByLabelText(/Reason/), 'bus broke down');
    await userEvent.click(screen.getByRole('button', { name: 'Move the booking' }));
    expect(await screen.findByText(/Mall → Port/)).toBeTruthy();
  });
});
