import { notFound } from 'next/navigation';
import { requireCustomer } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';
import { serviceIdSchema } from '@/features/shuttle-customer/schema';
import { customerShuttleService } from '@/features/shuttle-customer/service';
import { ShuttleRequestScreen } from '@/features/shuttle-customer/ui/Screens';

export const metadata = { title: 'Ride the campus shuttle', robots: { index: false, follow: false } };
export const dynamic = 'force-dynamic';

/**
 * Entered by a link the company shares (the shuttle has no public listing yet). The service id only selects WHAT to show: availability is public-safe
 * (no plates, no driver names) and an unknown, inactive, suspended or feature-off service all look the same: no day, so "not running today".
 */
export default async function ShuttleRequestPage({ params }: { params: Promise<{ serviceId: string }> }) {
  const { serviceId } = await params;
  if (!serviceIdSchema.safeParse(serviceId).success) notFound();
  const auth = await requireCustomer(`/my-bookings/shuttle/${serviceId}`);
  const c = { db: await createClient(), userId: auth.userId };
  const [availability, profile] = await Promise.all([customerShuttleService.availability(c, serviceId), customerShuttleService.profile(c)]);
  return <ShuttleRequestScreen availability={availability} profile={profile} />;
}
