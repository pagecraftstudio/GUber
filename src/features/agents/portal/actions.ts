'use server';
import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import { toClientError } from '@/lib/errors';
import { agentPortalService } from './service';
import { getAgentServiceContext } from './server';

const isNextSignal = (e: unknown) => typeof e === 'object' && e !== null && 'digest' in e && String((e as { digest: unknown }).digest).startsWith('NEXT_');
const str = (fd: FormData, k: string) => (typeof fd.get(k) === 'string' ? (fd.get(k) as string) : '');

/** Runs one write, then returns to the page with a notice. The agent is never in the form: the guard derives it from the signed-in user. */
async function go(page: '/agent/branches' | '/agent/team' | '/agent/sales' | '/agent/sell', permission: string, run: (ctx: Awaited<ReturnType<typeof getAgentServiceContext>>) => Promise<unknown>): Promise<never> {
  const ctx = await getAgentServiceContext(permission);
  let notice = 'saved';
  try { await run(ctx); } catch (e) {
    if (isNextSignal(e)) throw e;
    const c = toClientError(e).code;
    notice = c === 'conflict' ? 'exists' : c === 'not_found' ? 'missing' : c === 'business_rule' ? 'rule' : 'error';
  }
  revalidatePath(page);
  redirect(`${page}?notice=${notice}`);
}

export async function saveBranchAction(fd: FormData): Promise<void> {
  await go('/agent/branches', 'agent.branches.manage', (ctx) => agentPortalService.saveBranch(ctx, {
    branchId: str(fd, 'branchId') || undefined, name: str(fd, 'name'), address: str(fd, 'address'), city: str(fd, 'city'), governorate: str(fd, 'governorate'), phone: str(fd, 'phone'), status: str(fd, 'status') || 'active',
  }));
}
export async function addUserAction(fd: FormData): Promise<void> { await go('/agent/team', 'agent.users.manage', (ctx) => agentPortalService.addUser(ctx, { email: str(fd, 'email'), role: str(fd, 'role') })); }
export async function setUserAction(fd: FormData): Promise<void> { await go('/agent/team', 'agent.users.manage', (ctx) => agentPortalService.setUser(ctx, { agentUserId: str(fd, 'agentUserId'), role: str(fd, 'role'), status: str(fd, 'status') })); }
export async function setUserBranchesAction(fd: FormData): Promise<void> {
  await go('/agent/team', 'agent.users.manage', (ctx) => agentPortalService.setUserBranches(ctx, { agentUserId: str(fd, 'agentUserId'), branchIds: fd.getAll('branchIds').filter((v): v is string => typeof v === 'string') }));
}

export async function cancelRequestAction(fd: FormData): Promise<void> { await go('/agent/sales', 'agent.bookings.cancel', (ctx) => agentPortalService.cancelRequest(ctx, { requestId: str(fd, 'requestId'), reason: str(fd, 'reason') })); }
export async function recordCashAction(fd: FormData): Promise<void> { await go('/agent/sales', 'agent.collections.create', (ctx) => agentPortalService.recordCash(ctx, { requestId: str(fd, 'requestId'), reference: str(fd, 'reference') })); }
export async function requestRefundAction(fd: FormData): Promise<void> { await go('/agent/sales', 'agent.bookings.cancel', (ctx) => agentPortalService.requestRefund(ctx, { requestId: str(fd, 'requestId'), reason: str(fd, 'reason') })); }

export async function createSaleAction(fd: FormData): Promise<void> {
  const ctx = await getAgentServiceContext('agent.bookings.create');
  let ok = true;
  try {
    await agentPortalService.createSale(ctx, { tripId: str(fd, 'tripId'), branchId: str(fd, 'branchId'), customerName: str(fd, 'customerName'), customerPhone: str(fd, 'customerPhone'), seats: str(fd, 'seats'), mode: str(fd, 'mode'), idempotencyKey: str(fd, 'idempotencyKey') });
  } catch (e) {
    if (isNextSignal(e)) throw e;
    ok = false;
  }
  revalidatePath('/agent/sales');
  redirect(ok ? '/agent/sales?notice=saved' : '/agent/sell?notice=error');
}

/** Shows the tickets of one paid sale. Each call issues fresh QR codes (the old ones stop working), so it only runs when the person asks. */
export async function showTicketsAction(requestId: string): Promise<{ tickets: { index: number; status: string; payload: string | null }[] } | { error: true }> {
  const ctx = await getAgentServiceContext('agent.bookings.read');
  try { return { tickets: await agentPortalService.tickets(ctx, requestId) }; } catch (e) { if (isNextSignal(e)) throw e; return { error: true }; }
}
