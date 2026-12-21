'use server';
import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';
import type { AdminActionState } from '@/features/admin/action-state';
import { ROLE_SETS } from '@/features/platform/permissions';
import { toClientError } from '@/lib/errors';
import { getPlatformServiceContext } from '@/lib/service/server';
import { agentService } from './service';

const isNextSignal = (e: unknown) => typeof e === 'object' && e !== null && 'digest' in e && String((e as { digest: unknown }).digest).startsWith('NEXT_');
const str = (fd: FormData, k: string) => (typeof fd.get(k) === 'string' ? (fd.get(k) as string) : '');

/** Platform guard first (outside try/catch), then the service and Postgres authorise again. The owner is named by email; the id of the new agent comes from the database. */
export async function createAgentAction(_prev: AdminActionState, fd: FormData): Promise<AdminActionState> {
  const ctx = await getPlatformServiceContext(ROLE_SETS.superAdminOnly);
  try {
    await agentService.create(ctx, {
      name: str(fd, 'name'), ownerEmail: str(fd, 'ownerEmail'), legalName: str(fd, 'legalName'), phone: str(fd, 'phone'),
      email: str(fd, 'email'), businessType: str(fd, 'businessType'), taxNumber: str(fd, 'taxNumber'),
    });
    revalidatePath('/admin/agents');
    return { status: 'ok', message: 'Agent created. It stays pending until you approve it.' };
  } catch (e) {
    const c = toClientError(e);
    return { status: 'error', message: c.message, ...(c.fields ? { fields: c.fields } : {}) };
  }
}

export async function setAgentStatusAction(fd: FormData): Promise<void> {
  const ctx = await getPlatformServiceContext(ROLE_SETS.superAdminOnly);
  let notice = 'saved';
  try {
    await agentService.setStatus(ctx, str(fd, 'agentId'), { status: str(fd, 'status'), reason: str(fd, 'reason') });
  } catch (e) {
    if (isNextSignal(e)) throw e;
    notice = 'error';
  }
  revalidatePath('/admin/agents');
  redirect(`/admin/agents?notice=${notice}`);
}
