import 'server-only';
import { notFound, redirect } from 'next/navigation';
import { getAuthContext } from '@/lib/auth/context';
import { COMPANY_LOGIN_PATH } from '@/lib/auth/paths';
import { mapDbError } from '@/lib/db/map-error';
import { createClient } from '@/lib/supabase/server';
import { toAgentContext, type AgentServiceContext } from './context';

/** Guard for every /agent page and action. Signed-out -> sign in. Signed in but not an active member of an active agent -> 404 (the area is not discoverable). */
export async function getAgentServiceContext(permission?: string): Promise<AgentServiceContext> {
  const auth = await getAuthContext();
  if (!auth) redirect(`${COMPANY_LOGIN_PATH}?next=/agent`);
  const db = await createClient();
  const res = await db.rpc('agent_me');
  if (res.error) throw mapDbError(res.error);
  const ctx = toAgentContext(db, res.data);
  if (!ctx) notFound();
  if (permission && !ctx.permissions.has(permission)) redirect('/agent');
  return ctx;
}
