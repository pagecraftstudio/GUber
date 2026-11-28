import { createClient } from '@/lib/supabase/server';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createTenantServiceContext } from '@/lib/service/context';
import { shuttleService } from '@/features/shuttle/service';
import { RequestsBoardView } from '@/features/shuttle/RequestsBoardView';

export default async function ShuttleRequestsPage({ searchParams }: { searchParams: Promise<{ service?: string | string[] }> }) {
  const auth = await requireTenant(PERMISSIONS.shuttleRead);
  const ctx = createTenantServiceContext(await createClient(), auth);
  const [services, sp] = await Promise.all([shuttleService.listLiveServices(ctx), searchParams]);
  const wanted = Array.isArray(sp.service) ? sp.service[0] : sp.service;
  const serviceId = services.find((s) => s.id === wanted)?.id ?? services[0]?.id ?? null; // only a live service of this company can be picked
  const board = serviceId ? await shuttleService.requestsBoard(ctx, { serviceId }) : null;
  return <RequestsBoardView services={services.map((s) => ({ id: s.id, name: s.name }))} serviceId={serviceId} board={board} canConfirm={auth.membership.permissions.includes(PERMISSIONS.shuttleConfirm)} />;
}
