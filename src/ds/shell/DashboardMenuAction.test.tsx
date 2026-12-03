// @vitest-environment jsdom
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { DashboardMenuAction } from './DashboardMenuAction';

afterEach(() => { cleanup(); vi.unstubAllGlobals(); });
const answer = (body: unknown, ok = true) => vi.stubGlobal('fetch', vi.fn(async () => ({ ok, json: async () => body })));

describe('DashboardMenuAction', () => {
  it('shows the button when the server says the person has an operator area', async () => {
    answer({ href: '/dashboard' });
    render(<DashboardMenuAction label="My dashboard" />);
    expect(await screen.findByRole('button', { name: 'My dashboard' })).toBeTruthy();
  });
  it.each([[{ href: null }], [{}]])('renders nothing for a customer (%j)', async (body) => {
    answer(body);
    render(<DashboardMenuAction label="My dashboard" />);
    await waitFor(() => expect(fetch).toHaveBeenCalled());
    expect(screen.queryByRole('button')).toBeNull();
  });
  it('renders nothing when the request fails', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => { throw new Error('offline'); }));
    render(<DashboardMenuAction label="My dashboard" />);
    await waitFor(() => expect(fetch).toHaveBeenCalled());
    expect(screen.queryByRole('button')).toBeNull();
  });
});
