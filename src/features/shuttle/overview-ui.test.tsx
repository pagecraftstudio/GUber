// @vitest-environment jsdom
import axe from 'axe-core';
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
vi.mock('next/link', () => ({ default: ({ href, children, ...r }: { href: string; children: React.ReactNode }) => <a href={href} {...r}>{children}</a> }));
vi.mock('server-only', () => ({}));
vi.mock('./actions', () => ({ cancelShuttleDayFormAction: vi.fn() }));
import { DashboardLangProvider } from '@/features/dashboard/lang';
import { ShuttleOverviewView, type ShuttleOverviewProps } from './ShuttleOverviewView';
import type { OverviewSession, SessionState } from './types';

const sess = (state: SessionState): OverviewSession => ({ id: `s-${state}`, runNo: 1, plate: 'P1', driverName: 'Dina', direction: 'forward', stationName: 'A', capacity: 10, state } as OverviewSession);
const props = (state: SessionState | null, o: Partial<ShuttleOverviewProps> = {}): ShuttleOverviewProps => ({
  services: [{ id: 's', name: 'Campus' }], serviceId: 's', canOperate: true, canConfig: true, canCash: true, enabled: true,
  overview: { serviceDate: '2026-12-04', day: state ? { id: 'd', status: 'open', openedAt: '', stations: [] } : null, sessions: state ? [sess(state)] : [] }, ...o });
const view = (p: ShuttleOverviewProps, lang: 'en' | 'ar' = 'en') => render(<DashboardLangProvider value={lang}><ShuttleOverviewView {...p} /></DashboardLangProvider>);
const cls = (path: string) => screen.getAllByRole('link').find((a) => a.getAttribute('href')?.startsWith(path))!.className;
afterEach(cleanup);

describe('ShuttleOverviewView (grouped links)', () => {
  it('groups every link by when it is used and keeps all of them', () => {
    view(props('loading'));
    for (const g of ['During the day', 'End of day', 'Setup']) expect(screen.getByRole('group', { name: g })).toBeTruthy();
    expect(screen.getByRole('group', { name: 'During the day' }).querySelectorAll('a')).toHaveLength(3);
    expect(screen.getByRole('group', { name: 'End of day' }).querySelectorAll('a')).toHaveLength(2);
    expect(screen.getByRole('group', { name: 'Setup' }).querySelectorAll('a')).toHaveLength(1);
  });
  it('permissions still hide links, and an empty group disappears', () => {
    view(props('loading', { canOperate: false, canCash: false, canConfig: false }));
    expect(screen.queryByRole('group', { name: 'End of day' })).toBeNull();
    expect(screen.queryByRole('group', { name: 'Setup' })).toBeNull();
    expect(screen.getByRole('group', { name: 'During the day' }).querySelectorAll('a')).toHaveLength(2);
  });
  it('highlights Requests while buses run, and Close the day once every bus is done', () => {
    view(props('loading'));
    const plain = cls('/dashboard/shuttle/manifest');
    expect(cls('/dashboard/shuttle/requests')).not.toBe(plain);
    expect(cls('/dashboard/shuttle/close')).toBe(plain);
    cleanup();
    view(props('completed'));
    expect(cls('/dashboard/shuttle/close')).not.toBe(cls('/dashboard/shuttle/manifest'));
    expect(cls('/dashboard/shuttle/requests')).toBe(cls('/dashboard/shuttle/manifest'));
  });
  it('Cancel day sits in a closed disclosure and is offered only while every bus is ready', () => {
    view(props('ready'));
    const d = document.querySelector('details')!;
    expect(d).toBeTruthy(); expect(d.open).toBe(false);
    cleanup();
    view(props('loading'));
    expect(document.querySelector('details')).toBeNull();
  });
  it('Arabic renders and has no accessibility violations', async () => {
    const { container } = view(props('ready'), 'ar');
    expect(screen.getByRole('group', { name: 'نهاية اليوم' })).toBeTruthy();
    const r = await axe.run(container, { rules: { region: { enabled: false } } });
    expect(r.violations).toEqual([]);
  });
  it('lists earlier open days with a link to each, so a forgotten day can be closed; nothing when there are none', () => {
    view(props('ready', { earlier: ['2026-12-03', '2026-12-02'] }));
    expect(screen.getByText('A shuttle day was never closed')).toBeTruthy();
    expect(screen.getByRole('link', { name: '2026-12-03' }).getAttribute('href')).toBe('/dashboard/shuttle?service=s&date=2026-12-03');
    cleanup();
    view(props('ready', { earlier: [] }));
    expect(screen.queryByText('A shuttle day was never closed')).toBeNull();
  });
  it('viewing a past day sends the Close link to that same day', () => {
    view(props('completed', { date: '2026-12-03' }));
    expect(screen.getAllByRole('link').find((a) => a.getAttribute('href')?.startsWith('/dashboard/shuttle/close'))!.getAttribute('href')).toBe('/dashboard/shuttle/close?service=s&date=2026-12-03');
  });
});

describe('BackToShuttle', () => {
  it('goes back to the overview keeping the service, in both languages', async () => {
    const { BackToShuttle } = await import('./BackToShuttle');
    const { container } = render(<><BackToShuttle lang="en" serviceId="s1" /><BackToShuttle lang="ar" /></>);
    const links = container.querySelectorAll('a');
    expect(links[0]!.getAttribute('href')).toBe('/dashboard/shuttle?service=s1'); expect(links[0]!.textContent).toBe('Back to shuttle');
    expect(links[1]!.getAttribute('href')).toBe('/dashboard/shuttle'); expect(links[1]!.textContent).toBe('العودة إلى الشاتل');
  });
});
