import { createClient } from '@/lib/supabase/server';
import { requireTenant } from '@/lib/auth/guards';
import { PERMISSIONS } from '@/lib/auth/permission-keys';
import { createTenantServiceContext } from '@/lib/service/context';
import { shuttleService } from '@/features/shuttle/service';
import { shuttleCashService } from '@/features/shuttle-cash/service';
import { CashView } from '@/features/shuttle-cash/ui/CashView';

export const dynamic = 'force-dynamic'; // money: never cached

/** Office cash screen: today's totals, cash per person, unpaid finished rides, latest ledger rows. Needs shuttle.cash; voiding needs shuttle.config (checked again in the database). */
export default async function ShuttleCashPage({ searchParams }: { searchParams: Promise<{ service?: string | string[] }> }) {
  const auth = await requireTenant(PERMISSIONS.shuttleCash);
  const ctx = createTenantServiceContext(await createClient(), auth);
  const sp = await searchParams;
  const services = await shuttleService.listLiveServices(ctx);
  const wanted = Array.isArray(sp.service) ? sp.service[0] : sp.service;
  const serviceId = services.find((s) => s.id === wanted)?.id ?? services[0]?.id ?? null; // only a live service of this company can be picked
  const [unpaid, payments] = await Promise.all([serviceId ? shuttleCashService.unpaid(ctx, { serviceId }) : null, shuttleCashService.recentPayments(ctx)]);
  return <CashView services={services.map((s) => ({ id: s.id, name: s.name }))} serviceId={serviceId} unpaid={unpaid} payments={payments} canConfig={auth.membership.permissions.includes(PERMISSIONS.shuttleConfig)} />;
}
