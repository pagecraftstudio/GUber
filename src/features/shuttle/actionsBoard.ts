'use server';
import { revalidatePath } from 'next/cache';
import { normalizeDigits } from '@/ds/format/normalize-digits';
import { createClient } from '@/lib/supabase/server';
import { requireTenant } from '@/lib/auth/guards';
import { createTenantServiceContext } from '@/lib/service/context';
import { errorState, outcomeState, type FormState } from '@/features/dashboard/form-state';
import { shuttleService } from './service';
import type { DecisionResult } from './types';

/**
 * Server actions of the requests board (S4d). No company id is read from the form. A business answer such as "not enough seats" or "already
 * processed by someone else" is NOT an error: it comes back as an outcome the screen words, and the board is refreshed after every answer.
 */
const str = (f: FormData, k: string) => String(f.get(k) ?? '').trim();
const BOARD = '/dashboard/shuttle';

const decisionOutcome = (r: DecisionResult) => outcomeState({ code: r.outcome, ...(r.decidedByName ? { by: r.decidedByName } : {}), ...(r.decidedAt ? { at: r.decidedAt } : {}) });

async function run(work: () => Promise<FormState>): Promise<FormState> {
  let result: FormState;
  try {
    result = await work();
  } catch (e) {
    result = errorState(e);
  }
  revalidatePath(BOARD, 'layout'); // also after an error: a stale press must show what is true now
  return result;
}

export async function decideShuttleBookingFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async () => {
    const c = createTenantServiceContext(await createClient(), await requireTenant());
    const reason = str(f, 'reason') || undefined;
    return decisionOutcome(await shuttleService.decide(c, { bookingId: str(f, 'bookingId'), decision: str(f, 'decision'), key: str(f, 'key'), reason }));
  });
}

export async function cancelShuttleBookingFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async () => {
    const c = createTenantServiceContext(await createClient(), await requireTenant());
    return decisionOutcome(await shuttleService.cancelBooking(c, { bookingId: str(f, 'bookingId'), key: str(f, 'key'), reason: str(f, 'reason') }));
  });
}

/** `toName` is only the word shown on the answer when the seats are not enough; the destination itself is `toPos`, checked by the database. */
export async function addShuttleWalkInFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async () => {
    const c = createTenantServiceContext(await createClient(), await requireTenant());
    const r = await shuttleService.addWalkIn(c, {
      sessionId: str(f, 'sessionId'), toPos: Number(normalizeDigits(str(f, 'toPos'))), seats: Number(normalizeDigits(str(f, 'seats'))), key: str(f, 'key'),
    });
    const to = r.toName ?? (str(f, 'toName') || undefined);
    return r.outcome === 'confirmed'
      ? outcomeState({ code: 'walk_in_added', seats: r.seats, ...(to ? { to } : {}) })
      : outcomeState({ code: 'walk_in_no_capacity', free: r.freeSeats ?? 0, ...(to ? { to } : {}) });
  });
}
