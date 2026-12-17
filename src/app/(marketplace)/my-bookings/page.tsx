import { pillClass } from '@/ds/primitives/button-class';
import Link from 'next/link';
import { UiRoot } from '@/ui/UiRoot';
import { requireCustomer } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';
import { ratingsService } from '@/features/ratings/service';
import { RatingsPanel } from '@/features/ratings/ui/RatingsPanel';

export const metadata = { title: 'My bookings', robots: { index: false, follow: false } };

/**
 * Customer portal: bookings, tickets, QR boarding passes. Server guard first (signed out -> /login, staff/driver/admin ->
 * their own area); the data itself is only readable through RLS / RPCs that derive the customer from auth.uid().
 */
export default async function MyBookingsPage() {
  await requireCustomer();
  // A failed read must never block the bookings screen: no rating card is better than an error page.
  const rateable = await ratingsService.mine({ db: await createClient() }).catch(() => []);
  return (
    <>
      <div className="flex justify-end bg-surface-card px-4 py-2 text-sm"><div className="flex gap-4"><Link href="/my-bookings/shuttle" className={pillClass()}>My shuttle requests</Link><Link href="/my-bookings/bags" className={pillClass()}>My bag requests</Link><Link href="/my-subscriptions" className={pillClass()}>My subscriptions</Link></div></div>
      <RatingsPanel items={rateable} />
      <UiRoot initialView="customer" />
    </>
  );
}
