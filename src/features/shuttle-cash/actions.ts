'use server';
import { revalidatePath } from 'next/cache';
import { requireTenant } from '@/lib/auth/guards';
import { toClientError } from '@/lib/errors';
import { createTenantServiceContext, type TenantServiceContext } from '@/lib/service/context';
import { createClient } from '@/lib/supabase/server';
import { shuttleCashService as svc } from './service';
import type { PaymentAnswer } from './types';

/** Server actions of the cash layer. The tenant comes from the signed-in membership; a business answer (over collection, not boarded...) is a value inside `ok: true`. */
export type CashResult<T> = { ok: true; value: T } | { ok: false; code: string; detail?: string };
const isNextSignal = (e: unknown) => typeof e === 'object' && e !== null && 'digest' in e && String((e as { digest: unknown }).digest).startsWith('NEXT_');

async function guarded<T>(work: (c: TenantServiceContext) => Promise<T>): Promise<CashResult<T>> {
  let result: CashResult<T>;
  try {
    result = { ok: true, value: await work(createTenantServiceContext(await createClient(), await requireTenant())) };
  } catch (e) {
    if (isNextSignal(e)) throw e;
    const c = toClientError(e);
    result = { ok: false, code: c.code, ...(c.detail ? { detail: c.detail } : {}) };
  }
  revalidatePath('/driver/shuttle', 'layout'); // also after a refusal: a stale press must show what is true now
  revalidatePath('/dashboard/shuttle/cash');
  return result;
}

export async function collectPaymentAction(input: unknown): Promise<CashResult<PaymentAnswer>> { return guarded((c) => svc.collect(c, input)); }
export async function voidPaymentAction(input: unknown): Promise<CashResult<PaymentAnswer>> { return guarded((c) => svc.voidPayment(c, input)); }
export async function collectLatePaymentAction(input: unknown): Promise<CashResult<PaymentAnswer>> { return guarded((c) => svc.collectLate(c, input)); }
