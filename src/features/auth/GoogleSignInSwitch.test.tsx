// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor, fireEvent, cleanup } from '@testing-library/react';

const rpc = vi.fn(async () => ({ error: null }));
const row = { data: { google_enabled: false } as { google_enabled: boolean } | null, error: null as unknown };
vi.mock('@/ui/lib/real/supabaseBrowser', () => ({
  getSupabaseBrowser: () => ({ rpc, from: () => ({ select: () => ({ maybeSingle: async () => row }) }) }),
}));
import { GoogleSignInSwitch } from './GoogleSignInSwitch';

describe('GoogleSignInSwitch', () => {
  afterEach(cleanup);
  it('no row yet = off; turning on calls the RPC with true and flips the label', async () => {
    row.data = null;
    render(<GoogleSignInSwitch lang="en" />);
    await screen.findByText('Google sign-in is off');
    fireEvent.click(screen.getByRole('button', { name: 'Turn on' }));
    await screen.findByText('Google sign-in is on');
    expect(rpc).toHaveBeenCalledWith('set_my_google_sign_in', { p_enabled: true });
  });
  it('a failed save keeps the old state and shows an error', async () => {
    row.data = { google_enabled: true };
    rpc.mockResolvedValueOnce({ error: { message: 'x' } } as never);
    render(<GoogleSignInSwitch lang="en" />);
    await screen.findByText('Google sign-in is on');
    fireEvent.click(screen.getByRole('button', { name: 'Turn off' }));
    await waitFor(() => expect(screen.getByRole('alert').textContent).toMatch(/Could not save/));
    expect(screen.getByText('Google sign-in is on')).toBeTruthy();
  });
});
