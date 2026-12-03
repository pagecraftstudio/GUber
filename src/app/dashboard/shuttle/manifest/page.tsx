import { createClient } from '@/lib/supabase/server';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createTenantServiceContext } from '@/lib/service/context';
import { shuttleService } from '@/features/shuttle/service';
import { shuttleCashService } from '@/features/shuttle-cash/service';
import { ManifestView } from '@/features/shuttle/ManifestView';

export const dynamic = 'force-dynamic';

/** Read only. The payment column is filled only for staff who also hold shuttle.cash; everyone else gets no money figures at all. */
export default async function ShuttleManifestPage({ searchParams }: { searchParams: Promise<{ service?: string | string[] }> }) {
  const auth = await requireTenant(PERMISSIONS.shuttleRead);
  const ctx = createTenantServiceContext(await createClient(), auth);
  const [services, sp] = await Promise.all([shuttleService.listLiveServices(ctx), searchParams]);
  const wanted = Array.isArray(sp.service) ? sp.service[0] : sp.service;
  const serviceId = services.find((s) => s.id === wanted)?.id ?? services[0]?.id ?? null; // only a live service of this company can be picked
  const board = serviceId ? await shuttleService.requestsBoard(ctx, { serviceId }) : null;
  const canCash = auth.membership.permissions.includes(PERMISSIONS.shuttleCash);
  const unpaid = canCash && serviceId && board?.day ? Object.fromEntries((await shuttleCashService.unpaid(ctx, { serviceId })).unpaid.map((r) => [r.bookingId, r.balance])) : null;
  return <ManifestView services={services.map((s) => ({ id: s.id, name: s.name }))} serviceId={serviceId} board={board} unpaid={canCash ? (unpaid ?? {}) : null} />;
}
