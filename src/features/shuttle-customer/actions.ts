'use server';
import { revalidatePath } from 'next/cache';
import { requireCustomer } from '@/lib/auth/guards';
import { ensureCaptchaPass } from '@/lib/captcha/pass';
import { toClientError } from '@/lib/errors';
import { createClient } from '@/lib/supabase/server';
import { customerShuttleService } from './service';
import type { CancelAnswer, MyShuttleBooking, ShuttleTicket } from './types';

export type ShuttleResult<T> = { ok: true; value: T } | { ok: false; code: string; detail?: string };
const isNextSignal = (e: unknown) => typeof e === 'object' && e !== null && 'digest' in e && String((e as { digest: unknown }).digest).startsWith('NEXT_');

/** The customer is the session user; the company comes from the run row in the database. Nothing about either is read from the browser. */
async function guarded<T>(work: (c: { db: Awaited<ReturnType<typeof createClient>>; userId: string }) => Promise<T>): Promise<ShuttleResult<T>> {
  try {
    const auth = await requireCustomer('/my-bookings/shuttle');
    return { ok: true, value: await work({ db: await createClient(), userId: auth.userId }) };
  } catch (e) {
    if (isNextSignal(e)) throw e;
    const c = toClientError(e);
    return { ok: false, code: c.code, ...(c.detail ? { detail: c.detail } : {}) };
  }
}

/** Asks for seats. The request holds NO seat: staff confirm it. The captcha pass is verified here and consumed by the RPC only after every rule passed. */
export async function requestShuttleAction(input: unknown, captchaToken?: string | null): Promise<ShuttleResult<MyShuttleBooking>> {
  const r = await guarded(async (c) => {
    await ensureCaptchaPass(c.db, c.userId, 'booking', captchaToken); // no-op while enforcement is off
    return customerShuttleService.request(c, input);
  });
  if (r.ok) revalidatePath('/my-bookings/shuttle');
  return r;
}

export async function cancelShuttleBookingAction(input: unknown): Promise<ShuttleResult<CancelAnswer>> {
  const r = await guarded((c) => customerShuttleService.cancel(c, input));
  revalidatePath('/my-bookings/shuttle'); // also after "already processed": the list must show what is true now
  return r;
}

/** Issues a FRESH one-time token per seat (older screenshots stop working). Called on demand when the customer opens the tickets, never on a list render. */
export async function shuttleTicketsAction(bookingId: unknown): Promise<ShuttleResult<ShuttleTicket[]>> {
  return guarded((c) => customerShuttleService.tickets(c, bookingId));
}
