import { requireCustomer } from '@/lib/auth/guards';
import { createClient } from '@/lib/supabase/server';
import { MyBagRequests, type MyBagRow } from '@/features/bags/MyBagRequests';

export const metadata = { title: 'My bag requests', robots: { index: false, follow: false } };
export const dynamic = 'force-dynamic';

export default async function MyBagRequestsPage() {
  await requireCustomer();
  const { data } = await (await createClient()).rpc('my_bag_shipments');
  return <MyBagRequests rows={(data ?? []) as MyBagRow[]} />;
}
