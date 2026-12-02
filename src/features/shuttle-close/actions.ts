'use server';
import { revalidatePath } from 'next/cache';
import { requireTenant } from '@/lib/auth/guards';
import { toClientError } from '@/lib/errors';
import { createTenantServiceContext, type TenantServiceContext } from '@/lib/service/context';
import { createClient } from '@/lib/supabase/server';
import { shuttleCloseService as svc } from './service';
import type { CloseAnswer, ReconcileAnswer } from './types';

/** A business answer (blocked, mismatch...) is a value inside `ok: true`; a refusal is `ok: false` with a code. */
export type CloseResult<T> = { ok: true; value: T } | { ok: false; code: string; detail?: string };
const isNextSignal = (e: unknown) => typeof e === 'object' && e !== null && 'digest' in e && String((e as { digest: unknown }).digest).startsWith('NEXT_');

async function guarded<T>(work: (c: TenantServiceContext) => Promise<T>): Promise<CloseResult<T>> {
  let result: CloseResult<T>;
  try {
    result = { ok: true, value: await work(createTenantServiceContext(await createClient(), await requireTenant())) };
  } catch (e) {
    if (isNextSignal(e)) throw e;
    const c = toClientError(e);
    result = { ok: false, code: c.code, ...(c.detail ? { detail: c.detail } : {}) };
  }
  revalidatePath('/dashboard/shuttle', 'layout'); // also after a refusal: a stale press must show what is true now
  return result;
}

export async function closeDayAction(dayId: unknown): Promise<CloseResult<CloseAnswer>> { return guarded((c) => svc.close(c, dayId)); }
export async function reconcileDayAction(input: unknown): Promise<CloseResult<ReconcileAnswer>> { return guarded((c) => svc.reconcile(c, input)); }
