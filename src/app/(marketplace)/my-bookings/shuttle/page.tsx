import { requireCustomer } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';
import { customerShuttleService } from '@/features/shuttle-customer/service';
import { MyShuttleScreen } from '@/features/shuttle-customer/ui/Screens';

export const metadata = { title: 'My shuttle requests', robots: { index: false, follow: false } };
export const dynamic = 'force-dynamic';

/** Status page: a request is "not a confirmed seat yet" until staff confirm; the ticket QR appears only for a confirmed booking. Own bookings only (the RPC derives the customer from the session). */
export default async function MyShuttlePage() {
  const auth = await requireCustomer('/my-bookings/shuttle');
  const bookings = await customerShuttleService.mine({ db: await createClient(), userId: auth.userId });
  return <MyShuttleScreen bookings={bookings} serviceHref={null} />;
}
