'use server';
import { revalidatePath } from 'next/cache';
import { requireTenant } from '@/lib/auth/guards';
import { toClientError } from '@/lib/errors';
import { createTenantServiceContext, type TenantServiceContext } from '@/lib/service/context';
import { createClient } from '@/lib/supabase/server';
import type { ActionResult, WalkInResult } from '@/features/shuttle/types';
import { shuttleDriverService as svc } from './service';
import type { AlightAnswer, BoardAnswer, CloseAboardAnswer, DriverSession, IdentityCard, Manifest, VoidAnswer } from './types';

/**
 * Server actions of the driver layer (S5d). The tenant comes from the signed-in user's membership (requireTenant); nothing about a company is read
 * from the browser. Business answers (wrong station, already boarded...) are values inside `ok: true`; only real refusals are `ok: false`.
 */
export type DriverResult<T> = { ok: true; value: T } | { ok: false; code: string; detail?: string };
const isNextSignal = (e: unknown) => typeof e === 'object' && e !== null && 'digest' in e && String((e as { digest: unknown }).digest).startsWith('NEXT_');
const DRIVER = '/driver/shuttle';

async function guarded<T>(work: (c: TenantServiceContext) => Promise<T>, refresh: boolean): Promise<DriverResult<T>> {
  let result: DriverResult<T>;
  try {
    result = { ok: true, value: await work(createTenantServiceContext(await createClient(), await requireTenant())) };
  } catch (e) {
    if (isNextSignal(e)) throw e;
    const c = toClientError(e);
    result = { ok: false, code: c.code, ...(c.detail ? { detail: c.detail } : {}) };
  }
  if (refresh) revalidatePath(DRIVER, 'layout'); // also after a refusal: a stale press must show what is true now
  return result;
}

export const mySessionsAction = (): Promise<DriverResult<DriverSession[]>> => guarded((c) => svc.mySessions(c), false);
export const manifestAction = (sessionId: unknown): Promise<DriverResult<Manifest>> => guarded((c) => svc.manifest(c, sessionId), false);
export const identityAction = (input: unknown): Promise<DriverResult<IdentityCard>> => guarded((c) => svc.identity(c, input), false);

export const openLoadingAction = (i: unknown): Promise<DriverResult<ActionResult>> => guarded((c) => svc.openLoading(c, i), true);
export const closeLoadingAction = (i: unknown): Promise<DriverResult<ActionResult>> => guarded((c) => svc.closeLoading(c, i), true);
export const departAction = (i: unknown): Promise<DriverResult<ActionResult>> => guarded((c) => svc.depart(c, i), true);
export const arriveAction = (i: unknown): Promise<DriverResult<ActionResult>> => guarded((c) => svc.arrive(c, i), true);
export const boardTicketAction = (i: unknown): Promise<DriverResult<BoardAnswer>> => guarded((c) => svc.boardTicket(c, i), true);
export const boardWalkInAction = (i: unknown): Promise<DriverResult<BoardAnswer>> => guarded((c) => svc.boardWalkIn(c, i), true);
export const addWalkInAction = (i: unknown): Promise<DriverResult<WalkInResult>> => guarded((c) => svc.addWalkIn(c, i), true);
export const alightAction = (i: unknown): Promise<DriverResult<AlightAnswer>> => guarded((c) => svc.alight(c, i), true);
export const closeAboardAction = (i: unknown): Promise<DriverResult<CloseAboardAnswer>> => guarded((c) => svc.closeAboard(c, i), true);
export const voidBoardingAction = (i: unknown): Promise<DriverResult<VoidAnswer>> => guarded((c) => svc.voidBoarding(c, i), true);
