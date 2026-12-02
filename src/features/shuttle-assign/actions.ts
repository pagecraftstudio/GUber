'use server';
import { revalidatePath } from 'next/cache';
import { requireTenant } from '@/lib/auth/guards';
import { createTenantServiceContext } from '@/lib/service/context';
import { createClient } from '@/lib/supabase/server';
import { errorState, outcomeState, type FormState } from '@/features/dashboard/form-state';
import { shuttleAssignService as svc } from './service';
import type { SwapAnswer } from './types';

/**
 * Server actions of the assignments screen (S7d). No company id is read from the form. A business answer (not enough seats, too late, already done...)
 * is NOT an error: it comes back as an outcome the screen words, and the screens are refreshed after every answer, also after an error.
 */
const str = (f: FormData, k: string) => String(f.get(k) ?? '').trim();
const BOARD = '/dashboard/shuttle';

async function run(work: (c: ReturnType<typeof createTenantServiceContext>) => Promise<FormState>): Promise<FormState> {
  let result: FormState;
  try {
    result = await work(createTenantServiceContext(await createClient(), await requireTenant()));
  } catch (e) {
    result = errorState(e);
  }
  revalidatePath(BOARD, 'layout');
  return result;
}

/** Vehicle swap and resume share the answer; only the words differ. */
const swapOutcome = (r: SwapAnswer, done: string, noRoom: string): FormState => {
  if (r.outcome === 'replaced') return outcomeState({ code: done, n: r.affectedBookings });
  if (r.outcome === 'no_capacity') {
    return outcomeState({ code: noRoom, seats: r.newCapacity, segs: r.overloadedSegments, over: r.overloadedBookings.map((b) => ({ seats: b.seats, from: b.fromPos, to: b.toPos })) });
  }
  if (r.outcome === 'already_replaced') return outcomeState({ code: 'already_replaced' });
  return outcomeState({ code: 'unknown_outcome' });
};

export async function replaceShuttleDriverFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async (c) => {
    await svc.replaceDriver(c, { sessionId: str(f, 'sessionId'), newDriverId: str(f, 'newDriverId'), reason: str(f, 'reason'), key: str(f, 'key') });
    return outcomeState({ code: 'driver_replaced' });
  });
}

export async function replaceShuttleVehicleFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async (c) => swapOutcome(await svc.replaceVehicle(c, { sessionId: str(f, 'sessionId'), newBusId: str(f, 'newBusId'), reason: str(f, 'reason'), key: str(f, 'key') }), 'vehicle_replaced', 'vehicle_no_capacity'));
}

export async function haltShuttleSessionFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async (c) => {
    const r = await svc.halt(c, { sessionId: str(f, 'sessionId'), reason: str(f, 'reason'), key: str(f, 'key') });
    if (r.outcome === 'halted') return outcomeState({ code: 'halted', n: r.aboard });
    if (r.outcome === 'already_halted') return outcomeState({ code: 'already_halted' });
    if (r.outcome === 'not_in_transit') return outcomeState({ code: 'not_in_transit', state: r.state });
    return outcomeState({ code: 'unknown_outcome' });
  });
}

export async function resumeShuttleSessionFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async (c) => swapOutcome(await svc.resume(c, { sessionId: str(f, 'sessionId'), newBusId: str(f, 'newBusId'), reason: str(f, 'reason'), key: str(f, 'key') }), 'resumed', 'resume_no_capacity'));
}

export async function moveShuttleBookingFormAction(_prev: FormState, f: FormData): Promise<FormState> {
  return run(async (c) => {
    const r = await svc.moveBooking(c, { bookingId: str(f, 'bookingId'), toRunId: str(f, 'toRunId'), reason: str(f, 'reason'), key: str(f, 'key') });
    if (r.outcome === 'unknown') return outcomeState({ code: 'unknown_outcome' });
    return r.outcome === 'no_capacity' ? outcomeState({ code: 'move_no_capacity', segs: r.overloadedSegments }) : outcomeState({ code: r.outcome });
  });
}
