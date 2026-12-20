// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';

const h = vi.hoisted(() => ({ load: vi.fn(), session: vi.fn(), path: { v: '/' } }));
vi.mock('./actions', () => ({ loadMyOpenRatingsAction: h.load, submitRatingAction: vi.fn() }));
vi.mock('@/features/captcha/actions', () => ({ captchaEnforcedAction: vi.fn().mockResolvedValue(false) }));
vi.mock('@/ui/lib/real/supabaseBrowser', () => ({ getSupabaseBrowser: () => ({ auth: { getSession: h.session } }) }));
vi.mock('next/navigation', () => ({ usePathname: () => h.path.v }));

import { DsLangProvider } from '@/ds/lang';
import { RatingPopup } from './ui/RatingPopup';

const item = { bookingId: 'b1', tripId: 't1', companyName: 'Delta Bus', originName: 'Cairo', destinationName: 'Galala', departureAt: '2026-11-24T08:00:00Z', endedAt: '2026-11-24T10:00:00Z', state: 'open', opensAt: '', closesAt: '2026-12-08T10:00:00Z', myTripStars: null, myDriverStars: null };
const mount = () => render(<DsLangProvider value="en"><RatingPopup /></DsLangProvider>);

beforeEach(() => {
  HTMLDialogElement.prototype.showModal = function showModal(this: HTMLDialogElement) { this.setAttribute('open', ''); };
  HTMLDialogElement.prototype.close = function close(this: HTMLDialogElement) { this.removeAttribute('open'); };
  localStorage.clear(); h.path.v = '/'; h.load.mockReset().mockResolvedValue([item]); h.session.mockReset().mockResolvedValue({ data: { session: { user: { id: 'u' } } } }); document.documentElement.lang = 'en'; });
afterEach(cleanup);

describe('rating popup', () => {
  it('opens for a signed-in rider with an open rating', async () => {
    mount();
    expect(await screen.findByText('Delta Bus')).toBeTruthy();
  });
  it('signed out: no request at all', async () => {
    h.session.mockResolvedValue({ data: { session: null } });
    mount();
    await waitFor(() => expect(h.session).toHaveBeenCalled());
    expect(h.load).not.toHaveBeenCalled();
  });
  it('Later hides it and a second visit stays quiet', async () => {
    mount();
    fireEvent.click(await screen.findByRole('button', { name: 'Later' }));
    cleanup(); h.load.mockClear();
    mount();
    await new Promise((r) => setTimeout(r, 30));
    expect(h.load).not.toHaveBeenCalled();
  });
  it('never interrupts the booking flow', async () => {
    h.path.v = '/my-bookings/book/abc';
    mount();
    await new Promise((r) => setTimeout(r, 30));
    expect(h.session).not.toHaveBeenCalled();
  });
});
