import { createClient } from '@/lib/supabase/server';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createTenantServiceContext } from '@/lib/service/context';
import { busService } from '@/features/buses/service';
import { driverService } from '@/features/drivers/service';
import { shuttleService } from '@/features/shuttle/service';
import { shuttleAssignService } from '@/features/shuttle-assign/service';
import { AssignmentsView } from '@/features/shuttle-assign/ui/AssignmentsView';

export default async function ShuttleAssignmentsPage({ searchParams }: { searchParams: Promise<{ service?: string | string[] }> }) {
  const auth = await requireTenant(PERMISSIONS.shuttleRead);
  const ctx = createTenantServiceContext(await createClient(), auth);
  const has = (k: string) => auth.membership.permissions.includes(k);
  const [services, sp] = await Promise.all([shuttleService.listLiveServices(ctx), searchParams]);
  const wanted = Array.isArray(sp.service) ? sp.service[0] : sp.service;
  const serviceId = services.find((s) => s.id === wanted)?.id ?? services[0]?.id ?? null; // only a live service of this company can be picked
  const overview = serviceId ? await shuttleService.overview(ctx, { serviceId }) : null;
  const ids = overview?.sessions.map((s) => s.id) ?? [];
  const canAssign = has(PERMISSIONS.shuttleAssign);
  const canConfig = has(PERMISSIONS.shuttleConfig);
  // The pickers are only needed (and only readable) for someone who can change an assignment; the database re-checks every change.
  const [haltedIds, history, buses, drivers] = await Promise.all([
    shuttleAssignService.haltedSessionIds(ctx, ids),
    shuttleAssignService.history(ctx, ids),
    (canAssign || canConfig) && has(PERMISSIONS.busesRead) ? busService.list(ctx, { page: 1, pageSize: 100, status: 'active' }) : Promise.resolve(null),
    canAssign && has(PERMISSIONS.driversRead) ? driverService.list(ctx, { page: 1, pageSize: 100, status: 'active' }) : Promise.resolve(null),
  ]);
  return (
    <AssignmentsView services={services.map((s) => ({ id: s.id, name: s.name }))} serviceId={serviceId} overview={overview} haltedIds={haltedIds} history={history}
      buses={(buses?.items ?? []).map((b) => ({ id: b.id, plate: b.plateNumber, capacity: b.capacity }))} drivers={(drivers?.items ?? []).map((d) => ({ id: d.id, name: d.fullName }))}
      canAssign={canAssign} canConfig={canConfig} />
  );
}
