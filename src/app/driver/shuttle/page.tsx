import { readDriverLang } from '@/features/driver/read-lang';
import { shuttleCashService } from '@/features/shuttle-cash/service';
import { shuttleDriverService } from '@/features/shuttle-driver/service';
import { DriverShuttleView } from '@/features/shuttle-driver/ui/DriverShuttleView';
import { requireTenant } from '@/lib/auth/guards';
import { AppError } from '@/lib/errors';
import { createTenantServiceContext } from '@/lib/service/context';
import { createClient } from '@/lib/supabase/server';

export const metadata = { title: 'Shuttle' };
export const dynamic = 'force-dynamic'; // live bus state: never cached

/** The driver's shuttle screen. `?s=` picks one of the driver's own buses; an id that is not in the list the database returned is ignored. */
export default async function DriverShuttlePage({ searchParams }: { searchParams: Promise<{ s?: string | string[] }> }) {
  const lang = await readDriverLang();
  const ctx = createTenantServiceContext(await createClient(), await requireTenant());
  // A company without the shuttle feature (or a user without shuttle.drive) simply has no buses here; any other failure is a real error.
  const sessions = await shuttleDriverService.mySessions(ctx).catch((e: unknown) => {
    if (e instanceof AppError && e.code === 'forbidden') return [];
    throw e;
  });
  const wanted = (await searchParams).s;
  const current = sessions.find((s) => s.sessionId === wanted) ?? sessions[0];
  const manifest = current ? await shuttleDriverService.manifest(ctx, current.sessionId).catch((e: unknown) => {
    if (e instanceof AppError && e.code === 'not_found') return null; // the session ended between the two calls
    throw e;
  }) : null;
  const cash = current && manifest ? await shuttleCashService.driverCash(ctx, current.sessionId).catch(() => null) : null; // the cash card is optional: the bus screen works without it
  return <DriverShuttleView lang={lang} sessions={sessions} manifest={manifest} cash={cash} />;
}
