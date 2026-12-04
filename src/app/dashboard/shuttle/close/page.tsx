import { createClient } from '@/lib/supabase/server';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createTenantServiceContext } from '@/lib/service/context';
import { shuttleService } from '@/features/shuttle/service';
import { shuttleCloseService } from '@/features/shuttle-close/service';
import { dateOnlySchema } from '@/lib/validation/common';
import { CloseView } from '@/features/shuttle-close/ui/CloseView';

export const dynamic = 'force-dynamic'; // money: never cached

/** Close the day and reconcile cash. Reading needs shuttle.read, closing shuttle.operate, reconciling shuttle.config (all checked again in the database). */
export default async function ShuttleClosePage({ searchParams }: { searchParams: Promise<{ service?: string | string[]; date?: string | string[] }> }) {
  const auth = await requireTenant(PERMISSIONS.shuttleRead);
  const ctx = createTenantServiceContext(await createClient(), auth);
  const has = (k: string) => auth.membership.permissions.includes(k);
  const sp = await searchParams;
  const services = await shuttleService.listLiveServices(ctx);
  const wanted = Array.isArray(sp.service) ? sp.service[0] : sp.service;
  const serviceId = services.find((s) => s.id === wanted)?.id ?? services[0]?.id ?? null; // only a live service of this company can be picked
  const asked = Array.isArray(sp.date) ? sp.date[0] : sp.date;
  const date = dateOnlySchema.safeParse(asked).success ? asked : undefined; // anything else means today
  const [overview, open] = serviceId ? await Promise.all([shuttleService.overview(ctx, { serviceId, ...(date ? { date } : {}) }), shuttleService.openDays(ctx, { serviceId })]) : [null, []];
  const earlier = open.map((d) => d.serviceDate).filter((d) => d < (overview?.serviceDate ?? ''));
  const ledger = overview?.day ? await shuttleCloseService.ledger(ctx, overview.day.id) : null;
  const attention = overview?.day ? await shuttleCloseService.attention(ctx, overview.day.id) : null;
  return <CloseView services={services.map((s) => ({ id: s.id, name: s.name }))} serviceId={serviceId} ledger={ledger} canClose={has(PERMISSIONS.shuttleOperate)} canReconcile={has(PERMISSIONS.shuttleConfig)} attention={attention} earlier={earlier} />;
}
